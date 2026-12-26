"""店の状態の履歴（places.place_history）を作るための関数。

1 行が 1 店のある期間の状態で、valid_from から valid_to の前まで、その状態で公開していた。valid_to が NULL の行が今の状態。
状態は STATE の列で、どれかが変わるか表から消えると、その行を閉じて新しい行を足す。dbt の Python モデル
（models/places/stg/stg_place_history.py と models/places/mart/place_history.py）が使う。
"""

import json
import os
import urllib.request
from collections.abc import Iterator

import duckdb

STATE = (
    "name",
    "full_address",
    "city_code",
    "latitude",
    "longitude",
    "industry_code",
    "industry_detail_code",
    "status",
)
COLUMNS = (
    "poi_id varchar, valid_from timestamptz, valid_to timestamptz, name varchar, full_address varchar,"
    " city_code varchar, latitude double, longitude double, industry_code varchar, industry_detail_code varchar,"
    " status varchar"
)
DATASET = "https://data.queria.io/datasets/queria/poi/"
ALL_PREFECTURES = [f"{i:02d}" for i in range(1, 48)]


def prefectures() -> list[str]:
    """範囲の都道府県コード。macros/poi_area.sql の poi_prefectures と同じ規則（環境変数 POI_PREFECTURES、既定は全国）"""
    value = os.environ.get("POI_PREFECTURES", "all").strip()
    if value == "all":
        return ALL_PREFECTURES
    return [f"{int(c):02d}" for c in value.split(",") if c.strip()]


def is_published(session, table: str) -> bool:
    """公開中の places スキーマに表があるか。ビルドが同じ名前の表を書き直す前に呼ぶ"""
    return bool(
        session.execute(
            "select count(*) from information_schema.tables"
            " where table_catalog = 'poi' and table_schema = 'places' and table_name = ?",
            [table],
        ).fetchall()[0][0]
    )


def current_sql(table: str, address: str = "full_address", detail: str = "industry_detail_code") -> str:
    """店の表から、1 店 1 行の今の状態を取り出す。位置は 6 桁（約 10cm）に丸め、丸めの揺れを変化に数えない"""
    return f"""
        select
            poi_id, name, {address} as full_address, city_code,
            round(latitude, 6) as latitude, round(longitude, 6) as longitude,
            industry_code, {detail}::varchar as industry_detail_code, status
        from {table}
        qualify row_number() over (partition by poi_id order by status, name) = 1
    """


def step_sql(previous: str, current: str, at: str, codes: list[str]) -> str:
    """前の履歴（previous）に今の状態（current）を足した履歴を返す SQL。at は今の状態の時刻（timestamptz の SQL 式）。
    範囲（codes）の外の都道府県の店は、今回読んでいないので閉じない"""
    state = lambda t: "hash(" + ", ".join(f"{t}.{c}" for c in STATE) + ")"  # noqa: E731
    outside = (
        "false"
        if set(codes) >= set(ALL_PREFECTURES)
        else "left(o.city_code, 2) not in (" + ", ".join(f"'{c}'" for c in codes) + ")"
    )
    return f"""
        with open as (select * from {previous} where valid_to is null),
        same as (
            select o.poi_id
            from open as o
            join {current} as c using (poi_id)
            where {state('o')} = {state('c')}
        )
        select * from {previous} where valid_to is not null
        union all by name
        select o.* replace (
            case when s.poi_id is not null or (c.poi_id is null and {outside}) then null else {at} end as valid_to
        )
        from open as o
        left join same as s using (poi_id)
        left join {current} as c using (poi_id)
        union all by name
        select c.*, {at} as valid_from, null::timestamptz as valid_to
        from {current} as c
        anti join same as s using (poi_id)
    """


def _get(path: str) -> str:
    headers = {"User-Agent": os.environ.get("QUERIA_USER_AGENT") or "queria-build"}
    with urllib.request.urlopen(urllib.request.Request(DATASET + path, headers=headers), timeout=60) as r:
        return r.read().decode()


def versions() -> Iterator[tuple[str, str]]:
    """公開中の poi のバージョンを古い順に（ID、作った時刻）。main から最初の親をたどる"""
    found = []
    version = _get("refs/heads/main").strip()
    while version:
        record = json.loads(_get(f"versions/{version}/version.json"))
        found.append((version, record["created_at"]))
        version = (record.get("parents") or [None])[0]
    return reversed(found)


def rebuild(con) -> None:
    """公開中の poi の全バージョンを古い順に読み、temp.place_history を作る。place_history がまだ無いときに 1 度だけ使う。
    データファイルを読めないバージョンは飛ばす"""
    con.execute(f"create or replace temp table place_history ({COLUMNS})")
    for version, created_at in versions():
        con.execute(f"attach 'ducklake:{DATASET}metadata.db?v={version}' as poi_version (read_only)")
        columns = {
            (t, c)
            for t, c in con.execute(
                "select table_name, column_name from information_schema.columns"
                " where table_catalog = 'poi_version' and table_schema = 'places'"
            ).fetchall()
        }
        table = "places" if ("places", "poi_id") in columns else "place"
        address = "full_address" if (table, "full_address") in columns else "address"
        detail = "industry_detail_code" if (table, "industry_detail_code") in columns else "null"
        try:
            con.execute(
                "create or replace temp table place_snapshot as "
                + current_sql(f"poi_version.places.{table}", address, detail)
            )
        except duckdb.HTTPException:
            # データファイルが残っていないバージョン（今の置き場に移る前のもの）は飛ばす
            con.execute("detach poi_version")
            continue
        at = f"timestamptz '{created_at}'"
        con.execute(
            "create or replace temp table place_history_next as "
            + step_sql("temp.place_history", "temp.place_snapshot", at, ALL_PREFECTURES)
        )
        con.execute("create or replace temp table place_history as select * from temp.place_history_next")
        con.execute("detach poi_version")
    con.execute("drop table if exists temp.place_history_next")
    con.execute("drop table if exists temp.place_snapshot")
