"""手元でビルドした表から、次の版と比べるための控えを reference/history に書く。

    PYTHONPATH=. uv run python scripts/snapshot_history.py <ビルドした DuckDB のファイル>

台帳と Overture の過去の版は Queria にも配布元にも残らないので、比べるには手元で控えておくしかない。
- registry_<日付>.parquet: 飲食店営業の許可（int_registry_permit）。営業者の氏名・住所の列は台帳から読んでいないので入らない。
  int_registry_dropped が、次のビルドで消えた許可を探すのに使う
- place_<Overture のリリース>.csv: Overture と対応の付いた行（poi_id と overture_id）。int_overture_dropped が、
  次のリリースで対応していた点が消えたことを探すのに使う

同じ日・同じリリースの控えは書き直す。ビルドの一部ではない。公開するものは何も書かない。
"""

import sys
from datetime import date
from pathlib import Path

import duckdb

OUTPUT_DIR = Path("reference/history")


def main(path: str) -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(path, read_only=True)
    today = date.today().isoformat()
    registry = OUTPUT_DIR / f"registry_{today}.parquet"
    con.execute(
        f"""
        copy (
            select
                registry_source, source, city_code, name, address, business_type, permit_type, license_no,
                permit_date, expire_date, source_as_of, establishment_id, date '{today}' as snapshot_date
            from places.int_registry_permit
            where is_food_service
            order by registry_source, city_code, name, address, business_type, license_no
        ) to '{registry}' (format parquet, compression zstd)
        """
    )
    release = con.execute("select max(overture_release) from places.places").fetchone()[0]
    place = OUTPUT_DIR / f"place_{release}.csv"
    con.execute(
        f"""
        copy (
            select poi_id, status, overture_id, overture_release
            from places.places
            where overture_id is not null and status <> 'map_only'
            order by poi_id
        ) to '{place}' (header)
        """
    )
    for p in (registry, place):
        print(p, con.execute(f"select count(*) from '{p}'").fetchone()[0])


if __name__ == "__main__":
    main(sys.argv[1])
