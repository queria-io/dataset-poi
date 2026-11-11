"""突き合わせの材料を Queria から読み、正規化した列を足して parquet に落とす。

材料はどれも Queria で公開しているデータセットで、queria.connect() で読む。範囲は東京都。

- 台帳（registry.parquet）: 1 行が許可・届出 1 件。registry_kind が food（食品）か sanitation（環境衛生）
  - 23 区: japan_facilities.food.permit のうち区の取得元の行。中野区は業種の列に施設名が入っていて
    業種も有効期限も読めないので外す
  - 多摩・島しょ: metro_tokyo.hokenjo.food_establishment（都の保健所の台帳。八王子市・町田市は載っていない）
  - 多摩・島しょの理容所・美容所・クリーニング所・旅館: metro_tokyo.hokenjo.sanitation_facility
    （食品の台帳と同じ、都の保健所の管轄）。業種の列には施設の種別と営業形態を「クリーニング所(取次所)」の形で入れる
  - 営業者の氏名・住所・電話番号の列は読まない
- 公的な施設一覧（registry.parquet に registry_kind = facility_list で入れる）。台帳と同じく、一覧を芯にして
  Overture と突き合わせる。list_group は同じ施設が複数の一覧に載るときにまとめる単位
  - care: 介護サービス事業所（mhlw.kaigo.establishment）。事業所番号ごとに 1 行にし、サービスの種類をつなぐ
  - school: 学校（nlftp.facility.school）。休校・廃校を除く
  - childcare: 認可保育所・児童館（metro_tokyo.childcare）と、区市町村の子育て施設一覧（metro_tokyo.ods.preschool、
    hino.ods.preschool）
  - medical: 医療情報ネットの病院・診療所・歯科診療所・助産所・薬局（mhlw.iryo_joho_net.facility）。電話番号の列は無い
  - public: 区市町村の公共施設一覧（metro_tokyo.ods.public_facility、hino.ods.public_facility）。一覧には土地や
    公園・駐車場も載っている。店舗データの範囲の外のものは int_registry_permit が見分け、place_excluded に残す
- Overture（overture.parquet）: overturemaps.places.place の prefecture_code = 13 の行に、
  overturemaps.places.category の産業分類（中分類）を付けたもの。exclude_reason（low_confidence / duplicate）と
  duplicate_of も読む
- AllThePlaces（alltheplaces.parquet）: alltheplaces.places.place のうち、位置が東京都の区市町村
  （overturemaps.divisions.division_area）に入る行。島しょは範囲の外。
  data/alltheplaces_extra/ に AllThePlaces のスパイダーの出力（scrapy crawl -O の GeoJSON）を置くと、同じ形にして足す。
  上流に入る前のスパイダーを手元で回した結果を、上流と同じ扱い（official_store_list の根拠）で読むため

- Overture の過去のリリース（overture_history.parquet）: 配布元に残っている前のリリースの東京都の点。
  閉店の手がかりに使う。取り方は pipelines/overture_history.py にある

正規化の中身は pipelines/normalize.py にある。
"""

import json
import logging
import re
import unicodedata
from pathlib import Path

import duckdb
import queria
from queria.auth import resolve_token

from pipelines import normalize
from pipelines.overture_history import OUTPUT_DIR as HISTORY_DIR
from pipelines.overture_history import download_overture_history

logger = logging.getLogger("pipelines")

OUTPUT_DIR = Path("data/sources")
ALLTHEPLACES_EXTRA_DIR = Path("data/alltheplaces_extra")

# 駅名を読む範囲。東京都の本土と、都境をまたぐ駅名が店名に入る隣県の縁まで
STATION_BBOX = {"xmin": 138.9, "xmax": 140.0, "ymin": 35.45, "ymax": 35.95}

REGISTRY_WARDS = """
select
    'japan_facilities' as registry_source,
    'food' as registry_kind,
    source,
    city as city_name,
    name,
    address,
    phone,
    business_type,
    -- 渋谷区は業種が空で、許可番号の「渋保生食届第…」でしか許可と届出を分けられない
    case when license_no like '%届%' then '届出' else '許可' end as permit_type,
    cast(null as varchar) as application_type,
    license_no,
    license_date as permit_date,
    expire_date,
    cast(null as date) as source_as_of,
    lat,
    lon,
    -- 3 は町字の代表点。NULL は元データの座標
    coalesce(geocoding_level <= 3, false) as is_coarse_location,
    license_id
from japan_facilities.food.permit
where prefecture = '東京都'
  and city like '%区'
  and city <> '中野区'
"""

REGISTRY_TAMA = """
select
    'metro_tokyo' as registry_source,
    'food' as registry_kind,
    '東京都（保健医療局）食品関係営業許可台帳' as source,
    city_code,
    name,
    address,
    phone_number as phone,
    business_type,
    permit_type,
    -- 新規 / 更新。届出は空
    application_type,
    cast(null as varchar) as license_no,
    permit_date,
    cast(null as date) as expire_date,
    source_as_of,
    geo_lat as lat,
    geo_lon as lon,
    coalesce(geo_level = 'machiaza', false) as is_coarse_location,
    'CC-BY-4.0' as license_id
from metro_tokyo.hokenjo.food_establishment
"""

REGISTRY_SANITATION = """
select
    'metro_tokyo' as registry_source,
    'sanitation' as registry_kind,
    '東京都（保健医療局）環境衛生施設台帳' as source,
    city_code,
    name,
    address,
    building,
    phone_number as phone,
    facility_type || coalesce('(' || business_form || ')', '') as business_type,
    -- 旅館は許可、理容所・美容所・クリーニング所は開設の届出と確認
    case when facility_type = '旅館' then '許可' else '届出' end as permit_type,
    cast(null as varchar) as application_type,
    permit_number as license_no,
    permit_date,
    cast(null as date) as expire_date,
    source_as_of,
    geo_lat as lat,
    geo_lon as lon,
    coalesce(geo_level = 'machiaza', false) as is_coarse_location,
    'CC-BY-4.0' as license_id
from metro_tokyo.hokenjo.sanitation_facility
"""

FACILITY_LIST = """
with kaigo as (
    select
        establishment_number,
        any_value(name) as name,
        any_value(address) as address,
        any_value(phone) as phone,
        string_agg(distinct service_type, '・' order by service_type) as services,
        any_value(left(city_code, 5)) as city_code,
        any_value(latitude) as lat,
        any_value(longitude) as lon
    from mhlw.kaigo.establishment
    where prefecture_code = '13'
    group by establishment_number
),
ods_preschool as (
    select substr(org_code, 2, 5) as city_code, name, address, phone_number, facility_type, geo_lat, geo_lon, geo_level,
        facility_id
    from metro_tokyo.ods.preschool
    union all by name
    select left(local_government_code, 5) as city_code, name, address, phone_number, facility_type, geo_lat, geo_lon, geo_level,
        facility_id
    from hino.ods.preschool
),
ods_public as (
    select substr(org_code, 2, 5) as city_code, name, address, phone_number, geo_lat, geo_lon, geo_level, facility_id
    from metro_tokyo.ods.public_facility
    union all by name
    select left(local_government_code, 5) as city_code, name, address, phone_number, geo_lat, geo_lon, geo_level, facility_id
    from hino.ods.public_facility
)
-- 列の並びは最初の select に合わせる
select
    'facility_list' as registry_source, 'facility_list' as registry_kind, 'care' as list_group,
    '厚生労働省 介護サービス情報公表システム' as source, city_code, name, address, phone,
    '介護サービス事業所(' || services || ')' as business_type, establishment_number as license_no,
    lat, lon, false as is_coarse_location, 'JP-PDL-1.0' as license_id
from kaigo
union all
select
    'facility_list', 'facility_list', 'school', '国土数値情報 学校', left(admin_code, 5), school_name, address, null,
    '学校(' || school_class || ')', school_code, st_y(geometry), st_x(geometry), false, 'CC-BY-4.0'
from nlftp.facility.school
where admin_code like '13%' and coalesce(school_status, '') not in ('休校中', '廃校')
union all
select
    'facility_list', 'facility_list', 'childcare', '東京都福祉局 社会福祉施設等一覧', null, name, address, phone_number,
    '認可保育所', null, geo_lat, geo_lon, coalesce(geo_level = 'machiaza', false), 'CC-BY-4.0'
from metro_tokyo.childcare.nursery_school
union all
select
    'facility_list', 'facility_list', 'childcare', '東京都福祉局 社会福祉施設等一覧', null, name, address, phone_number,
    '児童館', null, geo_lat, geo_lon, coalesce(geo_level = 'machiaza', false), 'CC-BY-4.0'
from metro_tokyo.childcare.children_center
union all
select
    'facility_list', 'facility_list', 'childcare', '区市町村 子育て施設一覧', city_code, name, address, phone_number,
    '子育て施設(' || coalesce(facility_type, '') || ')', facility_id, geo_lat, geo_lon,
    coalesce(geo_level = 'machiaza', false), 'CC-BY-4.0'
from ods_preschool
union all
select
    'facility_list', 'facility_list', 'public', '区市町村 公共施設一覧', city_code, name, address, phone_number,
    '公共施設', facility_id, geo_lat, geo_lon, coalesce(geo_level = 'machiaza', false), 'CC-BY-4.0'
from ods_public
union all
select
    'facility_list', 'facility_list', 'medical', '厚生労働省 医療情報ネット', city_code, name, address, null,
    '医療機関(' || facility_type || ')', id, latitude, longitude, false, 'JP-PDL-1.0'
from mhlw.iryo_joho_net.facility
where prefecture_code = '13'
"""

OVERTURE = """
select
    p.id,
    p.name,
    p.name_ja,
    p.basic_category,
    p.taxonomy_primary,
    coalesce(c1.industry_major_code, c0.industry_major_code) as industry_major_code,
    coalesce(c1.industry_code, c0.industry_code) as industry_code,
    coalesce(c1.is_unattended, c0.is_unattended, false) as is_unattended,
    p.confidence,
    p.operating_status,
    p.brand_name,
    p.address,
    p.address_locality,
    p.phones,
    p.websites,
    p.source_datasets,
    p.source_licenses,
    p.latitude,
    p.longitude,
    left(p.local_government_code, 5) as city_code,
    p.release,
    p.exclude_reason,
    p.duplicate_of
from overturemaps.places.place as p
left join overturemaps.places.category as c1
    on c1.basic_category = p.basic_category and c1.taxonomy_primary = p.taxonomy_primary
left join overturemaps.places.category as c0
    on c0.basic_category = p.basic_category and c0.taxonomy_primary is null
where p.prefecture_code = '13'
"""

# 宅地建物取引業者（法人の本店）。mlit.license.real_estate_broker が Queria に公開されていれば FACILITY_LIST に足す。
# 座標が無いので、Overture の行とは名称・住所で突き合わせる。東京都の住所の行だけを読む
REAL_ESTATE_BROKER = """
select
    'facility_list', 'facility_list', 'real_estate', '国土交通省 建設業者・宅建業者等企業情報検索システム', null, name, address,
    null, '宅地建物取引業者', license_code, null, null, false, 'JP-PDL-1.0'
from mlit.license.real_estate_broker
where address like '東京都%'
"""

TOKYO_AREA = """
select left(local_government_code, 5) as city_code, geometry
from overturemaps.divisions.division_area
where prefecture_code = '13' and is_municipality and is_land
"""

ALLTHEPLACES = """
with tokyo as (
    select left(local_government_code, 5) as city_code, geometry
    from overturemaps.divisions.division_area
    where prefecture_code = '13' and is_municipality and is_land
)
select
    a.place_id,
    a.spider,
    a.brand,
    a.brand_wikidata,
    a.name,
    a.branch,
    a.category_key,
    a.category,
    a.is_unattended,
    a.address,
    a.phone,
    a.website,
    a.lat,
    a.lon,
    tokyo.city_code,
    a.run_date
from alltheplaces.places.place as a
join tokyo on st_contains(tokyo.geometry, a.geometry)
where a.lon between 138.9 and 140.0 and a.lat between 35.45 and 35.95
"""


def connect() -> queria.Connection:
    # トークンがあればレート制限が上がる。無ければ匿名で読む（材料はどれも公開のデータセット）
    token, _ = resolve_token()
    return queria.connect(token=token)


def table_exists(conn: queria.Connection, datasource: str, schema: str, table: str) -> bool:
    try:
        conn.sql(f"select 1 from {datasource}.{schema}.{table} limit 0")
    except Exception:  # noqa: BLE001  データセットか表が無ければ例外になる。種類は接続の実装で変わる
        return False
    return True


def tokyo_municipalities(conn: queria.Connection) -> list[tuple[str, str]]:
    return conn.sql(
        """
        select lg_code_5, city
        from lg_code.main.mart_lg_code
        where pref_code = '13' and code_type = 'municipality'
        """
    ).fetchall()


def station_names(conn: queria.Connection) -> list[str]:
    rows = conn.sql(
        f"""
        select distinct station_name
        from nlftp.railway.station
        where st_x(st_centroid(geometry)) between {STATION_BBOX["xmin"]} and {STATION_BBOX["xmax"]}
          and st_y(st_centroid(geometry)) between {STATION_BBOX["ymin"]} and {STATION_BBOX["ymax"]}
        """
    ).fetchall()
    return [r[0] for r in rows if r[0]]


def city_finder(municipalities: list[tuple[str, str]]):
    by_name = sorted(municipalities, key=lambda m: -len(m[1]))

    def city_of_address(address: str) -> str | None:
        """住所の頭の区市町村名からコードを読む。都の台帳で city_code が空の行（座標の付かない住所）に使う"""
        a = unicodedata.normalize("NFKC", address).strip()
        a = re.sub(r"^(東京都)+", "", a)
        a = re.sub(r"^西多摩郡", "", a)
        for code, name in by_name:
            if a.startswith(name):
                return code
        return None

    return city_of_address


def write_lookup(con: duckdb.DuckDBPyConnection, table: str, rows: list[dict]) -> None:
    """Python で作った対応表を DuckDB の表にする。JSON Lines を経由すると型を書かずに済む"""
    path = OUTPUT_DIR / f"_{table}.jsonl"
    with path.open("w") as f:
        for row in rows:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")
    con.execute(f"create or replace table {table} as select * from read_json('{path}', format = 'newline_delimited')")


def write(con: duckdb.DuckDBPyConnection, query: str, output: Path) -> int:
    con.execute(f"copy ({query}) to '{output}' (format parquet, compression zstd)")
    return con.execute(f"select count(*) from '{output}'").fetchone()[0]


NAME_COLUMNS = ["name_norm", "name_core", "has_brand", "name_bigrams", "romaji_core"]


def name_columns(alias: str, prefix: str = "") -> str:
    return ", ".join(f"{alias}.{c} as {prefix}{c}" for c in NAME_COLUMNS)


def download_sources() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    with connect() as conn:
        conn.execute("set enable_progress_bar = false")
        municipalities = tokyo_municipalities(conn)
        stations = station_names(conn)
        logger.info("municipalities: %d, station names: %d", len(municipalities), len(stations))
        normalize.configure([name for _, name in municipalities], stations)

        facility_list = FACILITY_LIST
        if table_exists(conn, "mlit", "license", "real_estate_broker"):
            facility_list += "union all" + REAL_ESTATE_BROKER
        extracts = {
            "registry_wards": REGISTRY_WARDS,
            "registry_tama": REGISTRY_TAMA,
            "registry_sanitation": REGISTRY_SANITATION,
            "facility_list": facility_list,
            "overture": OVERTURE,
            "alltheplaces": ALLTHEPLACES,
            "tokyo_area": TOKYO_AREA,
        }
        for name, query in extracts.items():
            path = OUTPUT_DIR / f"_{name}.parquet"
            conn.execute(f"copy ({query}) to '{path}' (format parquet, compression zstd)")
            logger.info("%s: fetched", name)

    current_release = duckdb.sql(f"select max(release) from '{OUTPUT_DIR}/_overture.parquet'").fetchone()[0]
    download_overture_history(current_release, OUTPUT_DIR / "_tokyo_area.parquet")
    normalize_sources(municipalities)


def alltheplaces_query(con: duckdb.DuckDBPyConnection) -> str:
    """取り込んだ AllThePlaces の行に、data/alltheplaces_extra/ のスパイダーの出力を同じ列で足す"""
    base = f"select * from '{OUTPUT_DIR}/_alltheplaces.parquet'"
    extra = sorted(ALLTHEPLACES_EXTRA_DIR.glob("*.geojson"))
    if not extra:
        return base
    con.execute("install spatial; load spatial")
    return f"""
        {base}
        union all by name
        select
            (f->>'$.properties."@spider"') || '/' || (f->>'$.id') as place_id,
            f->>'$.properties."@spider"' as spider,
            coalesce(f->>'$.properties."brand:ja"', f->>'$.properties.brand') as brand,
            f->>'$.properties."brand:wikidata"' as brand_wikidata,
            coalesce(f->>'$.properties."name:ja"', f->>'$.properties.name') as name,
            coalesce(f->>'$.properties."branch:ja"', f->>'$.properties.branch') as branch,
            k.category_key,
            f->>('$.properties.' || k.category_key) as category,
            false as is_unattended,
            coalesce(
                f->>'$.properties."addr:full"',
                nullif(concat_ws(' ', f->>'$.properties."addr:province"', f->>'$.properties."addr:city"',
                    f->>'$.properties."addr:street_address"'), '')
            ) as address,
            f->>'$.properties.phone' as phone,
            f->>'$.properties.website' as website,
            (f->>'$.geometry.coordinates[1]')::double as lat,
            (f->>'$.geometry.coordinates[0]')::double as lon,
            t.city_code,
            current_date as run_date
        from (
            select unnest(features) as f
            from read_json({[str(p) for p in extra]}, columns = {{features: 'JSON[]'}}, maximum_object_size = 1000000000)
        )
        cross join lateral (
            select case
                when f->>'$.properties.shop' is not null then 'shop'
                when f->>'$.properties.amenity' is not null then 'amenity'
                when f->>'$.properties.office' is not null then 'office'
                when f->>'$.properties.leisure' is not null then 'leisure'
                when f->>'$.properties.healthcare' is not null then 'healthcare'
                when f->>'$.properties.craft' is not null then 'craft'
            end as category_key
        ) as k
        join '{OUTPUT_DIR}/_tokyo_area.parquet' as t
            on st_contains(t.geometry, st_point((f->>'$.geometry.coordinates[0]')::double,
                (f->>'$.geometry.coordinates[1]')::double))
    """


def normalize_sources(municipalities: list[tuple[str, str]]) -> None:
    """取り込んだ行に正規化した列を足す。正規化は値ごとに 1 度だけ Python で計算し、表に結合する"""
    con = duckdb.connect()
    con.execute("set enable_progress_bar = false")
    con.execute("create table municipality (city_code varchar, city_name varchar)")
    con.executemany("insert into municipality values (?, ?)", municipalities)
    for name in ("registry_wards", "registry_tama", "registry_sanitation", "facility_list", "overture"):
        con.execute(f"create view {name} as select * from '{OUTPUT_DIR}/_{name}.parquet'")
    con.execute(f"create view alltheplaces as {alltheplaces_query(con)}")
    history = sorted(HISTORY_DIR.glob("overture_*.parquet"))
    if history:
        con.execute(f"create view overture_history as select * from read_parquet({[str(p) for p in history]})")
    else:
        con.execute("create view overture_history as select * from overture limit 0")

    def distinct(query: str) -> list:
        return [r[0] for r in con.execute(query).fetchall() if r[0]]

    names = distinct(
        """
        select name from registry_wards union select name from registry_tama union select name from registry_sanitation
        union select name from facility_list
        union select coalesce(name_ja, name) from overture union select name from overture
        union select coalesce(brand, name) from alltheplaces
        union select coalesce(brand, name) || coalesce(branch, '') from alltheplaces
        union select name from overture_history
        """
    )
    write_lookup(con, "name_lookup", [{"name": n, **normalize.name_features(n)} for n in names])
    logger.info("names: %d", len(names))

    city_of_address = city_finder(municipalities)
    addresses = distinct(
        """
        select address from registry_wards union select address from registry_tama
        union select address from registry_sanitation union select address from facility_list
        union select address from overture union select address_locality from overture
        """
    )
    write_lookup(
        con,
        "address_lookup",
        [{"address": a, "address_city_code": city_of_address(a), **normalize.address_features(a)} for a in addresses],
    )
    logger.info("addresses: %d", len(addresses))

    phones = distinct(
        """
        select phone from registry_wards union select phone from registry_tama
        union select phone from registry_sanitation union select phone from facility_list
        union select phone from alltheplaces
        """
    )
    write_lookup(
        con,
        "phone_lookup",
        [
            # 23 区の台帳には市外局番の無い 8 桁の番号がある
            {"phone": p, "phone_key": normalize.phone_key(p), "phone_key_ward": normalize.phone_key(p, "03")}
            for p in phones
        ],
    )
    overture_phones = distinct("select distinct phones from overture")
    write_lookup(con, "phones_lookup", [{"phones": p, "phone_keys": normalize.phone_keys(p)} for p in overture_phones])

    rows = write(
        con,
        f"""
        with registry as (
            select w.* exclude (city_name), m.city_code
            from registry_wards as w
            left join municipality as m using (city_name)
            union all by name
            select t.* exclude (city_code), coalesce(t.city_code, a.address_city_code) as city_code
            from registry_tama as t
            left join address_lookup as a using (address)
            union all by name
            select t.* exclude (city_code), coalesce(t.city_code, a.address_city_code) as city_code
            from registry_sanitation as t
            left join address_lookup as a using (address)
            union all by name
            select t.* exclude (city_code), coalesce(t.city_code, a.address_city_code) as city_code
            from facility_list as t
            left join address_lookup as a using (address)
        )
        select
            registry.*,
            municipality.city_name,
            {name_columns("n")},
            n.name_romaji,
            a.address_town,
            a.address_numbers,
            a.address_text,
            case when registry.city_code like '131%' then p.phone_key_ward else p.phone_key end as phone_key
        from registry
        left join municipality using (city_code)
        left join name_lookup as n using (name)
        left join address_lookup as a using (address)
        left join phone_lookup as p using (phone)
        """,
        OUTPUT_DIR / "registry.parquet",
    )
    logger.info("registry: %d rows", rows)

    rows = write(
        con,
        f"""
        select
            o.*,
            {name_columns("n")},
            {name_columns("n2", "alt_")},
            n.name_romaji,
            -- 住所（無ければ address_locality）の頭の区市町村名から読んだコード。位置の区市町村（city_code）と
            -- 食い違う行を見分ける
            coalesce(a.address_city_code, l.address_city_code) as address_city_code,
            a.address_town,
            a.address_numbers,
            p.phone_keys
        from overture as o
        left join name_lookup as n on n.name = coalesce(o.name_ja, o.name)
        left join name_lookup as n2 on n2.name = o.name
        left join address_lookup as a using (address)
        left join address_lookup as l on l.address = o.address_locality
        left join phones_lookup as p using (phones)
        """,
        OUTPUT_DIR / "overture.parquet",
    )
    logger.info("overture: %d rows", rows)

    rows = write(
        con,
        f"""
        select
            a.*,
            {name_columns("n")},
            {name_columns("n2", "branch_")},
            p.phone_key
        from alltheplaces as a
        left join name_lookup as n on n.name = coalesce(a.brand, a.name)
        left join name_lookup as n2 on n2.name = coalesce(a.brand, a.name) || coalesce(a.branch, '')
        left join phone_lookup as p using (phone)
        """,
        OUTPUT_DIR / "alltheplaces.parquet",
    )
    logger.info("alltheplaces: %d rows", rows)

    rows = write(
        con,
        f"""
        select h.id, h.name, h.basic_category, h.latitude, h.longitude, h.release, {name_columns("n")}
        from overture_history as h
        left join name_lookup as n using (name)
        """,
        OUTPUT_DIR / "overture_history.parquet",
    )
    logger.info("overture history: %d rows", rows)
