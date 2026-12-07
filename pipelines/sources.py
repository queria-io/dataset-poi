"""突き合わせの材料を Queria から読み、正規化した列を足して parquet に落とす。

材料はどれも Queria で公開しているデータセットで、queria.connect() で読む。範囲は PREFECTURES の都道府県
（環境変数 POI_PREFECTURES でカンマ区切りの都道府県コードを渡す。既定の all は全国）。

- 台帳（東京都以外）: japan_facilities.food.permit のうち、自治体（区市町村か都道府県）が自分の区域について公開した行。
  取得元の名前が区市町村名か都道府県名で始まる行だけを読む（ほかの自治体の一覧に混ざった行を除く）。住所の無い行と
  「市内一円」の行（露店・自動車）は位置が決まらないので読まない。住所は都道府県名と区市町村名から書き直す

- 台帳（全国）: mhlw.food.permit（食品衛生申請等システムの営業許可・届出）。電子申請された許可・届出だけが載る。
  業態は業種に「飲食店営業(居酒屋)」の形でつなぎ、廃業の届出のある行は廃業年月日を有効期限にする

- 台帳（全国の一部）: sanitation.registry.facility（都道府県・市が公開する理容所・美容所・クリーニング所の一覧）。
  公開した自治体の区域では台帳として数える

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
  - disability: 障害福祉サービス等事業所（mhlw.shougai.establishment）。事業所番号ごとに 1 行にする
  - medical_nlftp: 国土数値情報の医療機関（nlftp.facility.medical_institution）。医療情報ネットに無い医療機関を補う
  - public_nlftp: 国土数値情報の市区町村役場等及び公的集会施設（nlftp.facility.public_facility）
  - welfare: 国土数値情報の福祉施設（nlftp.facility.welfare）。介護・障害福祉の事業所の一覧に載る種類を除く
- 店でない場所の公的な一覧（landmark_list.parquet）: バス停（nlftp.transit.bus_stop）、湖沼（nlftp.water.lake）、
  指定緊急避難場所（gsi.main.emergency_evacuation_site）。places.landmark に載せる
- Wikidata の項目（wikidata.parquet）: wikidata.items の座標と日本語の名前のある項目。places.landmark で使う
- Overture（overture.parquet）: overturemaps.places.place の範囲の都道府県の行に、
  overturemaps.places.category の産業分類（中分類）を付けたもの。exclude_reason（low_confidence / duplicate）と
  duplicate_of も読む
- AllThePlaces（alltheplaces.parquet）: alltheplaces.places.place のうち、位置が範囲の都道府県の区市町村
  （overturemaps.divisions.division_area）に入る行。東京都の島しょは範囲の外。
  data/alltheplaces_extra/ に AllThePlaces のスパイダーの出力（scrapy crawl -O の GeoJSON）を置くと、同じ形にして足す。
  上流に入る前のスパイダーを手元で回した結果を、上流と同じ扱い（official_store_list の根拠）で読むため

- ブランドの運営会社（brand_operator.parquet）: AllThePlaces のブランドの Wikidata の項目から、運営会社の法人番号を
  wikidata.items の文（P3225・P137・P127・P749・P1716・P1830）でたどったもの。法人番号が 1 つに決まるブランドだけ

- Foursquare（foursquare.parquet）: foursquare.places.place のうち、位置が範囲の都道府県の外接矩形に入る行。
  店の実在の裏付け（int_place_foursquare）に使う。配布元が最後に確かめた日（date_refreshed）と閉店の日（date_closed）を読む

- Overture の過去のリリース（overture_history.parquet）: 配布元に残っている前のリリースの範囲の都道府県の点。
  閉店の手がかりに使う。取り方は pipelines/overture_history.py にある

正規化の中身は pipelines/normalize.py にある。
"""

import itertools
import json
import logging
import operator
import os
import re
import unicodedata
from collections.abc import Iterable
from pathlib import Path

import duckdb
import queria
from queria.auth import resolve_token

from pipelines import normalize
from pipelines.overture_history import bbox_condition, download_overture_history

logger = logging.getLogger("pipelines")

OUTPUT_DIR = Path("data/sources")
ALLTHEPLACES_EXTRA_DIR = Path("data/alltheplaces_extra")

# 範囲の都道府県コード。既定は全国（all）。東京都は都の台帳と区の台帳を読み、ほかは japan_facilities.food.permit の
# 区市町村の台帳を読む。台帳の無い区市町村も範囲に入れ、公的な施設一覧・公式の店舗一覧・地図データで載せる
ALL_PREFECTURES = [f"{i:02d}" for i in range(1, 48)]
_prefectures = os.environ.get("POI_PREFECTURES", "all").strip()
PREFECTURES = (
    ALL_PREFECTURES if _prefectures == "all" else [c.strip().zfill(2) for c in _prefectures.split(",") if c.strip()]
)
TOKYO = "13"

# 駅名を読む範囲は、範囲の都道府県の区域の外接矩形を、境をまたぐ駅名が店名に入る隣県の縁まで広げたもの。
# 東京都は島しょまで含めると外接矩形が広がりすぎるので、本土と隣県の縁の矩形を使う
STATION_MARGIN = 0.1
# 東京都の本土と隣県の縁。駅名と AllThePlaces はこの矩形で読む（AllThePlaces は本土の行だけを使う）
MAINLAND_BBOX = {TOKYO: (138.9, 35.45, 140.0, 35.95)}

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

REGISTRY_CITIES = """
select
    'japan_facilities' as registry_source,
    'food' as registry_kind,
    source,
    prefecture,
    city as city_name,
    name,
    case
        when replace(address, '　', '') like prefecture || '%' then address
        when replace(address, '　', '') like city || '%' then prefecture || address
        else prefecture || city || address
    end as address,
    phone,
    business_type,
    case when license_no like '%届%' then '届出' else '許可' end as permit_type,
    cast(null as varchar) as application_type,
    license_no,
    license_date as permit_date,
    expire_date,
    cast(null as date) as source_as_of,
    lat,
    lon,
    coalesce(geocoding_level <= 3, false) as is_coarse_location,
    license_id
from japan_facilities.food.permit
where prefecture in ({prefectures})
  -- 取得元の名前の頭が区市町村名か都道府県名の行。含むだけで見ると「東大阪市…」の一覧の大阪市の行も通る
  and (starts_with(source, city) or starts_with(source, prefecture))
  and nullif(trim(address), '') is not null
  and address not like '%一円%'
"""

# 食品衛生申請等システムの営業許可・届出（mhlw.food.permit）。全国の自治体の分を同じ形で読む。
# 載るのはシステムで電子申請された許可・届出だけで、自治体の台帳（japan_facilities など）と重なる店は
# 名称と住所で 1 店にまとまる。業態は「飲食店営業(居酒屋)」の形で業種につなぐ。
# 廃業の届出のある行は、廃業年月日を有効期限にする（有効でない許可になる）
REGISTRY_MHLW = """
select
    'mhlw' as registry_source,
    'food' as registry_kind,
    '食品衛生申請等システム（' || jurisdiction_prefecture || coalesce(jurisdiction_city, '') || '）' as source,
    jurisdiction_prefecture as prefecture,
    cast(null as varchar) as city_name,
    name,
    case
        when regexp_matches(address, '^(東京都|北海道|京都府|大阪府|.{{2,3}}県)') then address
        else jurisdiction_prefecture || address
    end as address,
    phone,
    business_type || coalesce('(' || business_form || ')', '') as business_type,
    regexp_replace(application_type, '\\(廃業\\)$', '') as permit_type,
    cast(null as varchar) as application_type,
    permit_number as license_no,
    permit_date,
    coalesce(closed_date, permit_expire_date) as expire_date,
    cast(null as date) as source_as_of,
    latitude as lat,
    longitude as lon,
    false as is_coarse_location,
    'JP-PDL-1.0' as license_id
from mhlw.food.permit
where jurisdiction_prefecture in ({prefectures})
  and address is not null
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

# 都道府県・市が公開する理容所・美容所・クリーニング所の一覧（sanitation.registry.facility）。全件の一覧なので、
# 公開した自治体の区域では台帳として数える。取得元の名前は公開した自治体の名前で始める（岐阜県と岐阜市は別の一覧）
REGISTRY_SANITATION_LISTS = """
select
    'sanitation' as registry_source,
    'sanitation' as registry_kind,
    case when source_id = 'gifu' then jurisdiction else publisher end || ' 理容所・美容所・クリーニング所の一覧' as source,
    regexp_extract(address, '^(東京都|北海道|京都府|大阪府|.{{2,3}}県)', 1) as prefecture,
    cast(null as varchar) as city_name,
    name,
    address,
    phone,
    facility_type || coalesce('(' || business_form || ')', '') as business_type,
    '届出' as permit_type,
    cast(null as varchar) as application_type,
    permit_number as license_no,
    confirmed_date as permit_date,
    cast(null as date) as expire_date,
    as_of_date as source_as_of,
    cast(null as double) as lat,
    cast(null as double) as lon,
    false as is_coarse_location,
    license_id
from sanitation.registry.facility
where regexp_extract(address, '^(東京都|北海道|京都府|大阪府|.{{2,3}}県)', 1) in ({prefectures})
"""

# 全国の公的な施設一覧。{codes} は範囲の都道府県コード、{prefix_like} は学校の行政区域コードの頭の条件
FACILITY_LIST = """
with kaigo as (
    select
        establishment_number,
        any_value(prefecture_code) as pref_code,
        any_value(name) as name,
        any_value(address) as address,
        any_value(phone) as phone,
        string_agg(distinct service_type, '・' order by service_type) as services,
        any_value(left(city_code, 5)) as city_code,
        any_value(latitude) as lat,
        any_value(longitude) as lon
    from mhlw.kaigo.establishment
    where prefecture_code in ({codes})
    group by establishment_number
)
-- 列の並びは最初の select に合わせる
select
    'facility_list' as registry_source, 'facility_list' as registry_kind, 'care' as list_group, pref_code,
    '厚生労働省 介護サービス情報公表システム' as source, city_code, name, address, phone,
    '介護サービス事業所(' || services || ')' as business_type, establishment_number as license_no,
    lat, lon, false as is_coarse_location, 'JP-PDL-1.0' as license_id
from kaigo
union all
select
    'facility_list', 'facility_list', 'school', left(admin_code, 2), '国土数値情報 学校', left(admin_code, 5), school_name,
    address, null, '学校(' || school_class || ')', school_code, st_y(geometry), st_x(geometry), false, 'CC-BY-4.0'
from nlftp.facility.school
where left(admin_code, 2) in ({codes}) and coalesce(school_status, '') not in ('休校中', '廃校')
union all
select
    'facility_list', 'facility_list', 'medical', prefecture_code, '厚生労働省 医療情報ネット', city_code, name, address, null,
    '医療機関(' || facility_type || ')', id, latitude, longitude, false, 'JP-PDL-1.0'
from mhlw.iryo_joho_net.facility
where prefecture_code in ({codes})
union all
-- 障害福祉サービス等事業所。1 行は事業所 × サービス種類なので、事業所番号ごとに 1 行にする。city_code は指定した
-- 自治体のコードなので使わず、住所から決める
select
    'facility_list', 'facility_list', 'disability', any_value(prefecture_code),
    '厚生労働省 障害福祉サービス等情報公表システム', null, arg_min(name, service_type),
    arg_min(address_city || coalesce(address_detail, ''), service_type), arg_min(phone, service_type),
    '障害福祉サービス事業所(' || string_agg(distinct service_type, '・' order by service_type) || ')',
    establishment_number, arg_min(latitude, service_type), arg_min(longitude, service_type), false, 'JP-PDL-1.0'
from mhlw.shougai.establishment
where prefecture_code in ({codes}) and latitude is not null
group by establishment_number
union all
-- 国土数値情報の医療機関。医療情報ネットに載っていない医療機関を補う（同じ医療機関は int_registry_permit で 1 店にまとめる）
select
    'facility_list', 'facility_list', 'medical_nlftp', area.pref_code, '国土数値情報 医療機関', area.city_code,
    m.institution_name, m.address, null, '医療機関(' || m.medical_class || ')', null,
    st_y(m.geometry), st_x(m.geometry), false, 'CC-BY-4.0'
from nlftp.facility.medical_institution as m
join '{area}' as area on st_contains(area.geometry, m.geometry)
union all
select
    'facility_list', 'facility_list', 'public_nlftp', left(admin_code, 2), '国土数値情報 市区町村役場等及び公的集会施設',
    left(admin_code, 5), facility_name, address, null, '公共施設(' || facility_class || ')', null,
    st_y(geometry), st_x(geometry), false, 'CC-BY-4.0'
from nlftp.facility.public_facility
where left(admin_code, 2) in ({codes})
union all
-- 国土数値情報の福祉施設。介護サービス・障害福祉サービスの事業所の一覧に載る種類は除く
select
    'facility_list', 'facility_list', 'welfare', left(admin_code, 2), '国土数値情報 福祉施設', left(admin_code, 5),
    -- 住所は一覧のまま（市区町村名を省いた所在地）。場所検索の場所の ID がこの住所から作られる
    institution_name, address, null,
    '福祉施設(' || coalesce(minor_class, middle_class) || ')', null, st_y(geometry), st_x(geometry),
    coalesce(position_accuracy_code <> 1, false), 'CC-BY-4.0'
from nlftp.facility.welfare
where left(admin_code, 2) in ({codes})
  and middle_class not in (
      '介護保険等の施設', '老人デイサービスセンター', '老人短期入所施設',
      '障害者サービス施設', '障害者支援施設', '児童発達支援センター', '障害児入所施設'
  )
"""

# 店でない場所の公的な一覧（バス停・湖沼・指定緊急避難場所）。places.landmark に載せる。
# 位置で範囲の区市町村を決める。湖沼は面の中の 1 点にする
LANDMARK_LIST = """
select 'bus' as source, null as source_id, b.stop_name as name, null as address, area.city_code,
    st_y(b.geometry) as lat, st_x(b.geometry) as lon, 'CC-BY-4.0' as license_id
from nlftp.transit.bus_stop as b
join '{area}' as area on st_contains(area.geometry, b.geometry)
where b.prefecture_code in ({codes})
union all
select 'lake', null, l.lake_name, null, area.city_code,
    st_y(st_pointonsurface(l.geometry)), st_x(st_pointonsurface(l.geometry)), 'CC-BY-4.0'
from nlftp.water.lake as l
join '{area}' as area on st_contains(area.geometry, st_pointonsurface(l.geometry))
union all
select 'evacuation', e.site_id, e.site_name, null, area.city_code, st_y(e.geometry), st_x(e.geometry), 'JP-GSI-PDL-1.0'
from gsi.main.emergency_evacuation_site as e
join '{area}' as area on st_contains(area.geometry, e.geometry)
"""

# Wikidata の項目のうち、座標と日本語の名前のある範囲の区市町村の項目。places.landmark で既存の行に QID を付け、
# 対応の付かない有名な場所（日本語版ウィキペディアの記事がある項目）を足す。座標は推奨のランクを先に採る
WIKIDATA = """
with coord as (
    select id, latitude as lat, longitude as lon
    from wikidata.items.statement
    where property = 'P625' and snak_type = 'value' and rank <> 'deprecated' and latitude is not null
    qualify row_number() over (partition by id order by rank = 'preferred' desc, ordinal) = 1
),
class as (
    select s.id, list(distinct s.value) as classes, list(distinct l.text) filter (where l.text is not null) as class_names
    from wikidata.items.statement as s
    left join wikidata.items.label as l on l.id = s.value and l.language = 'ja' and l.kind = 'label'
    where s.property = 'P31' and s.rank <> 'deprecated'
    group by s.id
),
-- 廃止・解体の日（P576）か閉鎖の日（P3999）のある項目
closed as (
    select distinct id from wikidata.items.statement
    where property in ('P576', 'P3999') and rank <> 'deprecated'
),
alias as (
    select id, list(text order by ordinal) as aliases
    from wikidata.items.label
    where language = 'ja' and kind = 'alias'
    group by id
)
select
    i.id as wikidata_id, i.label_ja as name, coalesce(alias.aliases, []) as aliases, area.city_code, c.lat, c.lon,
    coalesce(class.classes, []) as classes, coalesce(class.class_names, []) as class_names,
    i.sitelink_count, j.id is not null as has_jawiki, closed.id is not null as is_closed
from coord as c
join wikidata.items.item as i using (id)
join '{area}' as area on st_contains(area.geometry, st_point(c.lon, c.lat))
left join class using (id)
left join alias using (id)
left join closed using (id)
left join (select distinct id from wikidata.items.sitelink where site = 'jawiki') as j using (id)
where i.label_ja is not null
"""

# 東京都だけの公的な施設一覧（都の社会福祉施設等一覧と、区市町村の自治体標準オープンデータセット）
FACILITY_LIST_TOKYO = """
with ods_preschool as (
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
select
    'facility_list' as registry_source, 'facility_list' as registry_kind, 'childcare' as list_group, '13' as pref_code,
    '東京都福祉局 社会福祉施設等一覧' as source, null as city_code, name, address, phone_number as phone,
    '認可保育所' as business_type, null as license_no, geo_lat as lat, geo_lon as lon,
    coalesce(geo_level = 'machiaza', false) as is_coarse_location, 'CC-BY-4.0' as license_id
from metro_tokyo.childcare.nursery_school
union all
select
    'facility_list', 'facility_list', 'childcare', '13', '東京都福祉局 社会福祉施設等一覧', null, name, address, phone_number,
    '児童館', null, geo_lat, geo_lon, coalesce(geo_level = 'machiaza', false), 'CC-BY-4.0'
from metro_tokyo.childcare.children_center
union all
select
    'facility_list', 'facility_list', 'childcare', '13', '区市町村 子育て施設一覧', city_code, name, address, phone_number,
    '子育て施設(' || coalesce(facility_type, '') || ')', facility_id, geo_lat, geo_lon,
    coalesce(geo_level = 'machiaza', false), 'CC-BY-4.0'
from ods_preschool
union all
select
    'facility_list', 'facility_list', 'public', '13', '区市町村 公共施設一覧', city_code, name, address, phone_number,
    '公共施設', facility_id, geo_lat, geo_lon, coalesce(geo_level = 'machiaza', false), 'CC-BY-4.0'
from ods_public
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
    p.prefecture_code as pref_code,
    left(p.local_government_code, 5) as city_code,
    p.release,
    p.exclude_reason,
    p.duplicate_of
from overturemaps.places.place as p
left join overturemaps.places.category as c1
    on c1.basic_category = p.basic_category and c1.taxonomy_primary = p.taxonomy_primary
left join overturemaps.places.category as c0
    on c0.basic_category = p.basic_category and c0.taxonomy_primary is null
where p.prefecture_code in ({codes})
"""

# 宅地建物取引業者（法人の本店）。etsuran.real_estate.broker が Queria に公開されていれば FACILITY_LIST に足す。
# 座標が無いので、Overture の行とは名称・住所で突き合わせる。範囲の都道府県の住所の行だけを読む
REAL_ESTATE_BROKER = """
select
    'facility_list', 'facility_list', 'real_estate', p.pref_code,
    '国土交通省 建設業者・宅建業者等企業情報検索システム', null, b.name, b.address,
    null, '宅地建物取引業者', b.license_code, null, null, false, 'JP-PDL-1.0'
from etsuran.real_estate.broker as b
join (values {prefecture_values}) as p(pref_code, prefecture) on b.address like p.prefecture || '%'
"""

# 範囲の都道府県の区市町村の区域（東京都は島しょを含む）。政令指定都市は区の区域と重なるので、市の区域を除いて区の区域を使う
AREA = """
select prefecture_code as pref_code, left(local_government_code, 5) as city_code, geometry
from overturemaps.divisions.division_area
where prefecture_code in ({codes}) and is_municipality and is_land
  and left(local_government_code, 5) not in (
      select m.lg_code_5
      from lg_code.main.mart_lg_code as m
      join lg_code.main.mart_lg_code as w
          on w.pref_code = m.pref_code and w.code_type = 'ward' and starts_with(w.city, m.city)
      where m.pref_code in ({codes}) and m.code_type = 'municipality'
  )
"""

ALLTHEPLACES = """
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
    a.opening_hours,
    a.lat,
    a.lon,
    area.pref_code,
    area.city_code,
    a.run_date
from alltheplaces.places.place as a
join '{area}' as area on st_contains(area.geometry, a.geometry)
"""


# AllThePlaces のブランド（brand:wikidata）から運営会社の法人番号（P3225）を引く（wikidata.items）。
# 段の順に探し、最初に法人番号の見つかった段で法人番号が 1 つに決まるブランドだけを残す（2 つ以上なら決めない）:
# 0 ブランドの項目そのもの、1 運営者（P137）、2 所有者（P127）、3 親組織（P749）、
#   4 そのブランドをブランド（P1716）に持つ項目、5 そのブランドを所有物（P1830）に持つ項目
BRAND_OPERATOR = """
with brand as (
    select distinct brand_wikidata as brand from alltheplaces.places.place where brand_wikidata like 'Q%'
),
st as (
    select id, property, value, rank, ordinal
    from wikidata.items.statement
    where snak_type = 'value' and rank <> 'deprecated'
      and property in ('P3225', 'P137', 'P127', 'P749', 'P1716', 'P1830')
),
corp as (
    select id, value as corporate_number
    from st
    where property = 'P3225' and regexp_matches(value, '^\\d{{13}}$')
    qualify row_number() over (partition by id order by rank = 'preferred' desc, ordinal) = 1
),
candidate as (
    select brand, brand as operator, 0 as step, 'self' as relation from brand
    union all
    select s.id, s.value, case s.property when 'P137' then 1 when 'P127' then 2 else 3 end, s.property
    from st as s join brand as b on s.id = b.brand
    where s.property in ('P137', 'P127', 'P749')
    union all
    select s.value, s.id, case s.property when 'P1716' then 4 else 5 end, s.property
    from st as s join brand as b on s.value = b.brand
    where s.property in ('P1716', 'P1830')
),
hit as (
    select c.*, corp.corporate_number
    from candidate as c join corp on corp.id = c.operator
    qualify step = min(step) over (partition by brand)
)
select
    brand as brand_wikidata,
    min(operator) as operator_wikidata,
    any_value(corporate_number) as corporate_number,
    min(relation) as relation
from hit
group by brand
having count(distinct corporate_number) = 1
"""

FOURSQUARE = """
select
    f.fsq_place_id,
    f.name,
    f.tel,
    f.latitude,
    f.longitude,
    f.date_refreshed,
    f.date_closed,
    f.unresolved_flags,
    f.fsq_category_labels[1] as category_label
from foursquare.places.place as f
where {condition}
"""


# 台帳の取り込み。範囲に東京都が無ければ registry_wards などは作らない
REGISTRY_EXTRACTS = (
    "registry_wards",
    "registry_tama",
    "registry_sanitation",
    "registry_cities",
    "registry_mhlw",
    "registry_sanitation_lists",
)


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


Municipality = tuple[str, str, str]  # (区市町村コード 5 桁, 名称, 都道府県コード)


def municipalities(
    conn: queria.Connection,
) -> tuple[list[Municipality], dict[str, str]]:
    """範囲の都道府県の区市町村（政令指定都市の区を含む）と、都道府県コードから都道府県名への対応"""
    codes = sql_list(PREFECTURES)
    rows = conn.sql(
        f"""
        select lg_code_5, city, pref_code
        from lg_code.main.mart_lg_code
        where pref_code in ({codes}) and code_type in ('municipality', 'ward')
        """
    ).fetchall()
    prefectures = conn.sql(
        f"""
        select pref_code, prefecture
        from lg_code.main.mart_lg_code
        where pref_code in ({codes}) and code_type = 'prefecture'
        """
    ).fetchall()
    return rows, dict(prefectures)


def sql_list(values: list[str]) -> str:
    return ", ".join("'" + v.replace("'", "''") + "'" for v in values)


def area_bboxes(area: Path) -> dict[str, tuple[float, float, float, float]]:
    """都道府県コードごとの区域の外接矩形（xmin, ymin, xmax, ymax）"""
    con = duckdb.connect()
    con.execute("install spatial; load spatial")
    rows = con.execute(
        f"""
        select pref_code, min(st_xmin(geometry)), min(st_ymin(geometry)), max(st_xmax(geometry)), max(st_ymax(geometry))
        from '{area}'
        group by pref_code
        """
    ).fetchall()
    return {pref: tuple(box) for pref, *box in rows}


def station_names(conn: queria.Connection, bboxes: dict[str, tuple[float, float, float, float]]) -> list[str]:
    boxes = [
        MAINLAND_BBOX[pref]
        if pref in MAINLAND_BBOX
        else (xmin - STATION_MARGIN, ymin - STATION_MARGIN, xmax + STATION_MARGIN, ymax + STATION_MARGIN)
        for pref, (xmin, ymin, xmax, ymax) in bboxes.items()
    ]
    rows = conn.sql(
        f"""
        select distinct station_name
        from nlftp.railway.station
        where {bbox_condition(boxes, "st_x(st_centroid(geometry))", "st_y(st_centroid(geometry))")}
        """
    ).fetchall()
    return [r[0] for r in rows if r[0]]


def city_finder(municipalities: list[Municipality], prefectures: dict[str, str]):
    """住所の頭の区市町村名から区市町村コードを読む関数を作る。

    都道府県名が頭にあればその都道府県で、無ければ pref_code の都道府県で探す。区市町村名は長いものから比べ、
    政令指定都市の区は「大阪市北区」でも、市名を省いた「北区」でも読む。市名を省いた区名が同じ都道府県に 2 つ
    以上ある（大阪市北区と堺市北区）ときと、政令指定都市の名前の後に区名が読めないときは決めない（NULL）"""
    wards: dict[str, list[tuple[str, str]]] = {}
    for code, name, _ in municipalities:
        if (m := re.match(r"^(.+?市)(.+区)$", name)) is not None:
            wards.setdefault(m.group(1), []).append((code, m.group(2)))
    by_pref: dict[str, list[tuple[str, str]]] = {}
    for code, name, pref in municipalities:
        by_pref.setdefault(pref, []).append((code, name))
        if (m := re.match(r"^.+?市(.+区)$", name)) is not None:
            by_pref.setdefault(pref, []).append((code, m.group(1)))
    unique = {
        pref: sorted(
            ((code, name) for code, name in rows if sum(1 for _, n in rows if n == name) == 1),
            key=lambda m: -len(m[1]),
        )
        for pref, rows in by_pref.items()
    }
    pref_by_name = {name: code for code, name in prefectures.items()}
    # 「東京都東京都…」のように都道府県名が重なる台帳もある
    pref_pattern = re.compile("^(" + "|".join(re.escape(n) for n in pref_by_name) + ")+")
    county = re.compile(f"^(?:{normalize.COUNTY})")

    def city_of_address(address: str, pref_code: str | None) -> str | None:
        a = unicodedata.normalize("NFKC", address).replace("　", "").replace(" ", "").strip()
        if (m := pref_pattern.match(a)) is not None:
            pref_code = pref_by_name[m.group(1)]
            a = a[m.end() :]
        a = county.sub("", a, count=1)
        for code, name in unique.get(pref_code or "", []):
            if not a.startswith(name):
                continue
            if name not in wards:
                return code
            rest = a[len(name) :]
            return next((c for c, ward in wards[name] if rest.startswith(ward)), None)
        return None

    return city_of_address


def write_lookup(con: duckdb.DuckDBPyConnection, table: str, rows: Iterable[dict]) -> int:
    """Python で作った対応表を DuckDB の表にする。JSON Lines を経由すると型を書かずに済む。
    全国では行が数百万になるので、rows は 1 行ずつ書き出し、Python のリストに溜めない"""
    path = OUTPUT_DIR / f"_{table}.jsonl"
    count = 0
    with path.open("w") as f:
        for row in rows:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")
            count += 1
    con.execute(f"create or replace table {table} as select * from read_json('{path}', format = 'newline_delimited')")
    return count


def write(con: duckdb.DuckDBPyConnection, query: str, output: Path) -> int:
    con.execute(f"copy ({query}) to '{output}' (format parquet, compression zstd)")
    return con.execute(f"select count(*) from '{output}'").fetchone()[0]


NAME_COLUMNS = ["name_norm", "name_core", "has_brand", "name_bigrams", "romaji_core"]


def name_columns(alias: str, prefix: str = "") -> str:
    return ", ".join(f"{alias}.{c} as {prefix}{c}" for c in NAME_COLUMNS)


def download_sources() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    codes = sql_list(PREFECTURES)
    with connect() as conn:
        conn.execute("set enable_progress_bar = false")
        cities, prefectures = municipalities(conn)
        area = OUTPUT_DIR / "_area.parquet"
        conn.execute(f"copy ({AREA.format(codes=codes)}) to '{area}' (format parquet, compression zstd)")
        bboxes = area_bboxes(area)
        stations = {pref: station_names(conn, {pref: box}) for pref, box in bboxes.items()}
        logger.info("prefectures: %s, municipalities: %d", PREFECTURES, len(cities))

        facility_list = FACILITY_LIST.format(codes=codes, area=area)
        if TOKYO in PREFECTURES:
            facility_list += f"union all by name select * from ({FACILITY_LIST_TOKYO})"
        if table_exists(conn, "etsuran", "real_estate", "broker"):
            values = ", ".join(f"({sql_list([c])}, {sql_list([n])})" for c, n in prefectures.items())
            facility_list += "union all" + REAL_ESTATE_BROKER.format(prefecture_values=values)
        other_prefectures = [n for c, n in prefectures.items() if c != TOKYO]
        extracts = {
            "facility_list": facility_list,
            "overture": OVERTURE.format(codes=codes),
            "alltheplaces": ALLTHEPLACES.format(area=area)
            + f" where {bbox_condition([MAINLAND_BBOX.get(p, box) for p, box in bboxes.items()], 'a.lon', 'a.lat')}",
        }
        if TOKYO in PREFECTURES:
            extracts |= {
                "registry_wards": REGISTRY_WARDS,
                "registry_tama": REGISTRY_TAMA,
                "registry_sanitation": REGISTRY_SANITATION,
            }
        if other_prefectures:
            extracts["registry_cities"] = REGISTRY_CITIES.format(prefectures=sql_list(other_prefectures))
        if table_exists(conn, "mhlw", "food", "permit"):
            extracts["registry_mhlw"] = REGISTRY_MHLW.format(prefectures=sql_list(list(prefectures.values())))
        if table_exists(conn, "sanitation", "registry", "facility"):
            extracts["registry_sanitation_lists"] = REGISTRY_SANITATION_LISTS.format(
                prefectures=sql_list(list(prefectures.values()))
            )
        for name in REGISTRY_EXTRACTS:
            (OUTPUT_DIR / f"_{name}.parquet").unlink(missing_ok=True)
        for name, query in extracts.items():
            path = OUTPUT_DIR / f"_{name}.parquet"
            conn.execute(f"copy ({query}) to '{path}' (format parquet, compression zstd)")
            logger.info("%s: fetched", name)
        landmark = OUTPUT_DIR / "landmark_list.parquet"
        conn.execute(
            f"copy ({LANDMARK_LIST.format(codes=codes, area=area)}) to '{landmark}' (format parquet, compression zstd)"
        )
        logger.info("landmark_list: fetched")
        brand_operator = OUTPUT_DIR / "brand_operator.parquet"
        query = (
            BRAND_OPERATOR.format()
            if table_exists(conn, "wikidata", "items", "statement")
            else "select null::varchar as brand_wikidata, null::varchar as operator_wikidata,"
            " null::varchar as corporate_number, null::varchar as relation limit 0"
        )
        conn.execute(f"copy ({query}) to '{brand_operator}' (format parquet, compression zstd)")
        logger.info("brand_operator: fetched")
        wikidata = OUTPUT_DIR / "wikidata.parquet"
        conn.execute(f"copy ({WIKIDATA.format(area=area)}) to '{wikidata}' (format parquet, compression zstd)")
        logger.info("wikidata: fetched")
        foursquare = OUTPUT_DIR / "foursquare.parquet"
        condition = bbox_condition(list(bboxes.values()), "f.longitude", "f.latitude")
        conn.execute(
            f"copy ({FOURSQUARE.format(condition=condition)}) to '{foursquare}' (format parquet, compression zstd)"
        )
        logger.info("foursquare: fetched")

    current_release = duckdb.sql(f"select max(release) from '{OUTPUT_DIR}/_overture.parquet'").fetchone()[0]
    history = download_overture_history(current_release, area, bboxes)
    normalize_sources(cities, prefectures, stations, history)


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
            f->>'$.properties.opening_hours' as opening_hours,
            (f->>'$.geometry.coordinates[1]')::double as lat,
            (f->>'$.geometry.coordinates[0]')::double as lon,
            t.pref_code,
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
        join '{OUTPUT_DIR}/_area.parquet' as t
            on st_contains(t.geometry, st_point((f->>'$.geometry.coordinates[0]')::double,
                (f->>'$.geometry.coordinates[1]')::double))
    """


def configure_prefecture(cities: list[Municipality], prefecture: str, stations: list[str]) -> None:
    """名称・住所の正規化を 1 つの都道府県の区市町村名と駅名で設定する。ほかの都道府県の駅名（大阪の「本町」）を
    東京の店名から外さないよう、都道府県ごとに設定し直して計算する"""
    names = [name for _, name, _ in cities]
    wards = [m.group(1) for name in names if (m := re.match(r"^.+?市(.+区)$", name))]
    normalize.configure(names + wards, stations, [prefecture])


def normalize_sources(
    cities: list[Municipality],
    prefectures: dict[str, str],
    stations: dict[str, list[str]],
    history: list[Path],
) -> None:
    """取り込んだ行に正規化した列を足す。正規化は都道府県ごと・値ごとに 1 度だけ Python で計算し、表に結合する"""
    con = duckdb.connect()
    con.execute("set enable_progress_bar = false")
    con.execute("create table municipality (city_code varchar, city_name varchar, pref_code varchar)")
    con.executemany("insert into municipality values (?, ?, ?)", cities)
    con.execute(
        r"""
        create table ward as
        select city_code, regexp_extract(city_name, '^(.+?市).+区$', 1) as parent_name
        from municipality
        where regexp_matches(city_name, '^.+?市.+区$')
        """
    )
    con.execute("create table prefecture (pref_code varchar, prefecture varchar)")
    con.executemany("insert into prefecture values (?, ?)", list(prefectures.items()))
    registries = [n for n in REGISTRY_EXTRACTS if (OUTPUT_DIR / f"_{n}.parquet").exists()]
    for name in (*registries, "facility_list", "overture"):
        con.execute(f"create view {name} as select * from '{OUTPUT_DIR}/_{name}.parquet'")
    con.execute(f"create view alltheplaces as {alltheplaces_query(con)}")
    if history:
        # 過去のリリースの点に、区域から都道府県を付ける
        con.execute("install spatial; load spatial")
        con.execute(
            f"""
            create table overture_history as
            select h.*, a.pref_code
            from read_parquet({[str(p) for p in history]}) as h
            join '{OUTPUT_DIR}/_area.parquet' as a on st_contains(a.geometry, st_point(h.longitude, h.latitude))
            """
        )
    else:
        con.execute("create view overture_history as select * from overture limit 0")

    # 台帳を 1 つの形にする。pref_code は住所から区市町村を読むときの都道府県
    parts = {
        "registry_wards": "select w.* exclude (city_name), '13' as pref_code, m.city_code"
        " from registry_wards as w left join municipality as m on m.pref_code = '13' and m.city_name = w.city_name",
        "registry_tama": "select *, '13' as pref_code from registry_tama",
        "registry_sanitation": "select *, '13' as pref_code from registry_sanitation",
        "registry_cities": "select c.* exclude (prefecture, city_name), p.pref_code, m.city_code as name_city_code"
        " from registry_cities as c join prefecture as p using (prefecture)"
        " left join municipality as m on m.pref_code = p.pref_code and m.city_name = c.city_name",
        "registry_mhlw": "select r.* exclude (prefecture, city_name), p.pref_code, cast(null as varchar) as name_city_code"
        " from registry_mhlw as r join prefecture as p using (prefecture)",
        "registry_sanitation_lists": "select r.* exclude (prefecture, city_name), p.pref_code,"
        " cast(null as varchar) as name_city_code"
        " from registry_sanitation_lists as r join prefecture as p using (prefecture)",
    }
    con.execute(
        "create view registry_raw as "
        + " union all by name ".join(
            [parts[n] for n in registries]
            # 東京都の台帳が無い範囲でも列をそろえる（building は環境衛生の台帳だけにある）
            + [
                "select *, cast(null as varchar) as name_city_code, cast(null as varchar) as building from facility_list"
            ]
        )
    )

    def distinct(query: str) -> list:
        return [r[0] for r in con.execute(query).fetchall() if r[0]]

    # 都道府県の順に並べて読み、都道府県ごとに正規化を設定し直す。都道府県ごとに全体を走査し直さない
    names = con.execute(
        """
        select pref_code, name from (
            select pref_code, name from registry_raw
            union select pref_code, coalesce(name_ja, name) from overture union select pref_code, name from overture
            union select pref_code, coalesce(brand, name) from alltheplaces
            union select pref_code, coalesce(brand, name) || coalesce(branch, '') from alltheplaces
            union select pref_code, name from overture_history
        )
        order by pref_code
        """
    ).fetchall()
    addresses = con.execute(
        """
        select pref_code, address from (
            select distinct pref_code, address from registry_raw where address is not null
            union select pref_code, address from overture where address is not null
            union select pref_code, address_locality from overture where address_locality is not null
        )
        order by pref_code
        """
    ).fetchall()
    city_of_address = city_finder(cities, prefectures)

    def by_prefecture(rows: list[tuple[str, str]]):
        """範囲の都道府県ごとに正規化を設定し、その都道府県の値を返す"""
        for pref, group in itertools.groupby(rows, key=operator.itemgetter(0)):
            if pref not in prefectures:
                continue
            configure_prefecture([c for c in cities if c[2] == pref], prefectures[pref], stations[pref])
            yield pref, (v for _, v in group)

    def name_rows():
        for pref, values in by_prefecture(names):
            yield from ({"pref_code": pref, "name": n, **normalize.name_features(n)} for n in values if n)

    def address_rows():
        for pref, values in by_prefecture(addresses):
            yield from (
                {
                    "pref_code": pref,
                    "address": a,
                    "address_city_code": city_of_address(a, pref),
                    **normalize.address_features(a),
                }
                for a in values
            )

    logger.info("names: %d", write_lookup(con, "name_lookup", name_rows()))
    logger.info("addresses: %d", write_lookup(con, "address_lookup", address_rows()))

    phones = distinct("select phone from registry_raw union select phone from alltheplaces")
    write_lookup(
        con,
        "phone_lookup",
        [
            # 23 区の台帳には市外局番の無い 8 桁の番号がある
            {
                "phone": p,
                "phone_key": normalize.phone_key(p),
                "phone_key_ward": normalize.phone_key(p, "03"),
            }
            for p in phones
        ],
    )
    overture_phones = distinct("select distinct phones from overture")
    write_lookup(
        con,
        "phones_lookup",
        [{"phones": p, "phone_keys": normalize.phone_keys(p)} for p in overture_phones],
    )

    rows = write(
        con,
        f"""
        with registry as (
            -- 一覧の区市町村コードが政令指定都市の市のコード（学校の 27100 など）で、住所からその市の区が読めるときは区にする。
            -- Overture と区域は区のコードなので、市のコードのままだと突き合わせにも範囲にも入らない
            select
                r.* exclude (city_code, name_city_code),
                case
                    when wa.parent_name = pm.city_name then a.address_city_code
                    else coalesce(r.city_code, a.address_city_code, r.name_city_code)
                end as city_code
            from registry_raw as r
            left join address_lookup as a using (pref_code, address)
            left join ward as wa on wa.city_code = a.address_city_code
            left join municipality as pm on pm.city_code = r.city_code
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
        left join municipality on municipality.city_code = registry.city_code
        left join name_lookup as n on n.pref_code = registry.pref_code and n.name = registry.name
        left join address_lookup as a on a.pref_code = registry.pref_code and a.address = registry.address
        left join phone_lookup as p on p.phone = registry.phone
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
            -- 食い違う行を見分ける。同じ政令指定都市の別の区のときは、区境の近くの書き方の揺れとして位置の区にそろえる
            case
                when wa.parent_name = wc.parent_name then o.city_code
                else coalesce(a.address_city_code, l.address_city_code)
            end as address_city_code,
            a.address_town,
            a.address_numbers,
            p.phone_keys
        from overture as o
        left join name_lookup as n on n.pref_code = o.pref_code and n.name = coalesce(o.name_ja, o.name)
        left join name_lookup as n2 on n2.pref_code = o.pref_code and n2.name = o.name
        left join address_lookup as a on a.pref_code = o.pref_code and a.address = o.address
        left join address_lookup as l on l.pref_code = o.pref_code and l.address = o.address_locality
        left join ward as wa on wa.city_code = coalesce(a.address_city_code, l.address_city_code)
        left join ward as wc on wc.city_code = o.city_code
        left join phones_lookup as p on p.phones = o.phones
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
        left join name_lookup as n on n.pref_code = a.pref_code and n.name = coalesce(a.brand, a.name)
        left join name_lookup as n2
            on n2.pref_code = a.pref_code and n2.name = coalesce(a.brand, a.name) || coalesce(a.branch, '')
        left join phone_lookup as p on p.phone = a.phone
        """,
        OUTPUT_DIR / "alltheplaces.parquet",
    )
    logger.info("alltheplaces: %d rows", rows)

    rows = write(
        con,
        f"""
        select h.id, h.name, h.basic_category, h.latitude, h.longitude, h.release, {name_columns("n")}
        from overture_history as h
        left join name_lookup as n on n.pref_code = h.pref_code and n.name = h.name
        """,
        OUTPUT_DIR / "overture_history.parquet",
    )
    logger.info("overture history: %d rows", rows)
