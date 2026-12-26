{# 範囲の都道府県の台帳（食品営業許可・届出、環境衛生施設）と公的な施設一覧を 1 つの形にしたもの。1 行が許可・届出か一覧の 1 件。
   名称・住所・電話番号の正規化は int_registry が足す。pref_code は住所から区市町村を読むときの都道府県。
   - 23 区: japan_facilities.food.permit のうち区の取得元の行。中野区は業種の列に施設名が入っていて業種も有効期限も読めないので外す
   - 多摩・島しょ: metro_tokyo.hokenjo（都の保健所の台帳。八王子市・町田市は載っていない）の食品と環境衛生施設
   - 東京都以外: japan_facilities.food.permit のうち、自治体が自分の区域について公開した行。住所の無い行と「市内一円」の行は読まない
   - 全国: mhlw.food.permits（食品衛生申請等システム。電子申請された許可・届出だけ。座標の無い行は所在地から geocoder で求めた座標）。廃業の届出のある行は廃業年月日を有効期限にする。
     permits に載る廃業は直近 1 か月分だけなので、それより前の廃業は mhlw.food.closed_permits（電話番号は無い）から足す
   - 全国の一部: sanitation.registry.facilities（都道府県・市の理容所・美容所・クリーニング所の一覧。座標・区市町村コードは所在地から geocoder で求めたもの）
   - 公的な施設一覧（registry_kind = facility_list）: 介護・学校・医療・障害福祉・公共施設・福祉施設・保育・宅建業者
   legal_entity_number は運営者の法人番号（食品衛生申請等システムの申請者、介護・障害福祉の事業所を運営する法人）。
   自治体の台帳に廃業日がある行（渋谷区など）も、廃業日を有効期限にする。
   営業者の氏名・住所・電話番号の列は読まない。名称の欄に営業者が入っている一覧（鹿児島県・鹿児島市・豊田市・福島市・高崎市）は、
   法人・団体の名前の行だけ読む #}

{#- 同じ事業所がサービスの種類ごとに名称・住所を変えて載る。ビルドごとに採る行が変わらないよう、サービスの種類・名称・住所の
    順で先の行に決める -#}
{%- set care_order = "struct_pack(s := service_type, n := name, a := coalesce(address, ''))" %}
{%- set disability_order = "struct_pack(s := service_type, n := name, a := concat(address_city, address_detail))" %}
{#- 名称の欄に屋号でなく営業者（法人名か個人の氏名）が入っている一覧。取得元の名前の頭で見分ける -#}
{%- set operator_named = "(starts_with(source, '鹿児島県 鹿児島県食品営業許可') or starts_with(source, '鹿児島市 食品営業許可全施設一覧') or starts_with(source, '豊田市 食品営業許可') or starts_with(source, '福島市食品営業許可') or starts_with(source, '高崎市食品営業許可'))" %}
{%- set organization_pattern = "株式会社|有限会社|合同会社|合資会社|合名会社|法人|組合|公社|協会|連合会|㈱|㈲|（株）|\\(株\\)|（有）|\\(有\\)" %}
{%- set organization_name = "trim(regexp_replace(name, '[ 　]*(（代）|\\(代\\)|㈹|代表|理事長|組合長|会長|社長|取締役).*$', ''), ' 　')" %}
{% set tokyo = '13' in poi_prefectures() %}
{% set others = poi_prefectures() | reject('equalto', '13') | list %}

with municipality as {{ poi_municipality() }},
prefecture as {{ poi_prefecture() }},
{% if tokyo %}
wards as (
    select
        'japan_facilities' as registry_source,
        'food' as registry_kind,
        source,
        city as city_name,
        name,
        address,
        phone,
        business_type,
        -- 許可と届出は許可番号の「…食届第…」で分ける
        case when license_no like '%届%' then '届出' else '許可' end as permit_type,
        cast(null as varchar) as application_type,
        license_no,
        license_date as permit_date,
        coalesce(closed_date, expire_date) as expire_date,
        closed_date,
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
),
tama as (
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
        geo_latitude as lat,
        geo_longitude as lon,
        coalesce(geo_level = 'machiaza', false) as is_coarse_location,
        'CC-BY-4.0' as license_id
    from metro_tokyo.public_health_centers.food_establishments
),
tokyo_sanitation as (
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
        geo_latitude as lat,
        geo_longitude as lon,
        coalesce(geo_level = 'machiaza', false) as is_coarse_location,
        'CC-BY-4.0' as license_id
    from metro_tokyo.public_health_centers.sanitation_facilities
),
tokyo_list as (
    with ods_preschool as (
        select substr(org_code, 2, 5) as city_code, name, address, phone_number, facility_type, geo_latitude as geo_lat, geo_longitude as geo_lon, geo_level,
            facility_id
        from metro_tokyo.ods.preschools
    ),
    ods_public as (
        select substr(org_code, 2, 5) as city_code, name, address, phone_number, geo_latitude as geo_lat, geo_longitude as geo_lon, geo_level, facility_id
        from metro_tokyo.ods.public_facilities
    )
    select
        'facility_list' as registry_source, 'facility_list' as registry_kind, 'childcare' as list_group, '13' as pref_code,
        '東京都福祉局 社会福祉施設等一覧' as source, null as city_code, name, address, phone_number as phone,
        '認可保育所' as business_type, null as license_no, geo_latitude as lat, geo_longitude as lon,
        coalesce(geo_level = 'machiaza', false) as is_coarse_location, 'CC-BY-4.0' as license_id
    from metro_tokyo.childcare.nursery_schools
    union all
    select
        'facility_list', 'facility_list', 'childcare', '13', '東京都福祉局 社会福祉施設等一覧', null, name, address, phone_number,
        '児童館', null, geo_latitude, geo_longitude, coalesce(geo_level = 'machiaza', false), 'CC-BY-4.0'
    from metro_tokyo.childcare.children_centers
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
),
{% endif %}
{% if others %}
cities as (
    select
        'japan_facilities' as registry_source,
        'food' as registry_kind,
        source,
        prefecture,
        city as city_name,
        -- 福島市の一覧は法人名の後ろに代表者の肩書と氏名が付く。肩書から後ろを落とす
        case when {{ operator_named }} then {{ organization_name }} else name end as name,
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
        coalesce(closed_date, expire_date) as expire_date,
        closed_date,
        cast(null as date) as source_as_of,
        lat,
        lon,
        coalesce(geocoding_level <= 3, false) as is_coarse_location,
        license_id
    from japan_facilities.food.permit
    where prefecture in (select prefecture from prefecture where pref_code <> '13')
      -- 取得元の名前の頭が区市町村名か都道府県名の行。含むだけで見ると「東大阪市…」の一覧の大阪市の行も通る
      and (starts_with(source, city) or starts_with(source, prefecture))
      and nullif(trim(address), '') is not null
      and address not like '%一円%'
      -- 名称の欄が営業者の名前の一覧は、法人・団体と分かる名前の行だけ読む。個人の氏名を店名として載せない
      and (not {{ operator_named }} or regexp_matches({{ organization_name }}, '{{ organization_pattern }}'))
),
{% endif %}
mhlw_permit as (
    select * from mhlw.food.permits
    union all by name
    select *
    from mhlw.food.closed_permits as c
    where not exists (
        select 1 from mhlw.food.permits as p
        where p.jurisdiction_code = c.jurisdiction_code
          and p.facility_id = c.facility_id
          and p.business_type is not distinct from c.business_type
          and p.permit_number is not distinct from c.permit_number
          and p.closed_date is not distinct from c.closed_date
    )
),
mhlw as (
    select
        'mhlw' as registry_source,
        'food' as registry_kind,
        '食品衛生申請等システム（' || jurisdiction_prefecture || coalesce(jurisdiction_city, '') || '）' as source,
        jurisdiction_prefecture as prefecture,
        cast(null as varchar) as city_name,
        name,
        case
            when regexp_matches(address, '^(東京都|北海道|京都府|大阪府|.{2,3}県)') then address
            else jurisdiction_prefecture || address
        end as address,
        phone,
        business_type || coalesce('(' || business_form || ')', '') as business_type,
        regexp_replace(application_type, '\(廃業\)$', '') as permit_type,
        cast(null as varchar) as application_type,
        permit_number as license_no,
        permit_date,
        coalesce(closed_date, permit_expire_date) as expire_date,
        closed_date,
        cast(null as date) as source_as_of,
        latitude as lat,
        longitude as lon,
        -- 配布元に座標の無い行は所在地から geocoder で求めた座標。machiaza は町字の代表点
        coalesce(geocoding_level = 'machiaza', false) as is_coarse_location,
        'JP-PDL-1.0' as license_id,
        -- 申請者が法人のときの法人番号。申請者の名前・住所は読まない
        case when {{ is_legal_entity_number('legal_entity_number') }} then legal_entity_number end as legal_entity_number
    from mhlw_permit
    where jurisdiction_prefecture in (select prefecture from prefecture)
      and address is not null
),
sanitation_lists as (
    select
        'sanitation' as registry_source,
        'sanitation' as registry_kind,
        case when source_id = 'gifu' then jurisdiction else publisher end || ' 理容所・美容所・クリーニング所の一覧' as source,
        regexp_extract(address, '^(東京都|北海道|京都府|大阪府|.{2,3}県)', 1) as prefecture,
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
        -- 座標は所在地から geocoder で求めたもの。市区町村・都道府県の代表点は店の位置ではないので使わない
        case when geocoding_level not in ('pref', 'city') then latitude end as lat,
        case when geocoding_level not in ('pref', 'city') then longitude end as lon,
        coalesce(geocoding_level = 'machiaza', false) as is_coarse_location,
        case when geocoding_level <> 'pref' then city_code end as city_code,
        license_id
    from sanitation.registry.facilities
    where regexp_extract(address, '^(東京都|北海道|京都府|大阪府|.{2,3}県)', 1) in (select prefecture from prefecture)
),
facility_list as (
    with kaigo as (
        select
            establishment_number,
            min(prefecture_code) as pref_code,
            arg_min(name, {{ care_order }}) as name,
            arg_min(address, {{ care_order }}) as address,
            arg_min(phone, {{ care_order }}) as phone,
            string_agg(distinct service_type, '・' order by service_type) as services,
            arg_min(left(city_code, 5), {{ care_order }}) as city_code,
            arg_min(latitude, {{ care_order }}) as lat,
            arg_min(longitude, {{ care_order }}) as lon
        from mhlw.long_term_care.establishments
        where prefecture_code in ({{ poi_codes() }})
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
        'facility_list', 'facility_list', 'school', left(city_code, 2), '国土数値情報 学校', city_code, school_name,
        address, null, '学校(' || school_class || ')', school_code, st_y(geometry), st_x(geometry), false, 'CC-BY-4.0'
    from nlftp.facility.schools
    where left(city_code, 2) in ({{ poi_codes() }}) and coalesce(school_status, '') not in ('休校中', '廃校')
    union all
    select
        'facility_list', 'facility_list', 'medical', prefecture_code, '厚生労働省 医療情報ネット', city_code, name, address, null,
        '医療機関(' || facility_type || ')', id, latitude, longitude, false, 'JP-PDL-1.0'
    from mhlw.medical_facilities.facilities
    where prefecture_code in ({{ poi_codes() }})
    union all
    -- 障害福祉サービス等事業所。1 行は事業所 × サービス種類なので、事業所番号ごとに 1 行にする。city_code は指定した
    -- 自治体のコードなので使わず、住所から決める
    select
        'facility_list', 'facility_list', 'disability', min(prefecture_code),
        '厚生労働省 障害福祉サービス等情報公表システム', null, arg_min(name, {{ disability_order }}),
        arg_min(address_city || coalesce(address_detail, ''), {{ disability_order }}), arg_min(phone, {{ disability_order }}),
        '障害福祉サービス事業所(' || string_agg(distinct service_type, '・' order by service_type) || ')',
        establishment_number, arg_min(latitude, {{ disability_order }}), arg_min(longitude, {{ disability_order }}), false, 'JP-PDL-1.0'
    from mhlw.disability_welfare.establishments
    where prefecture_code in ({{ poi_codes() }}) and latitude is not null
    group by establishment_number
    union all
    -- 国土数値情報の医療機関。医療情報ネットに載っていない医療機関を補う（同じ医療機関は int_registry_permit で 1 店にまとめる）
    select
        'facility_list', 'facility_list', 'medical_nlftp', area.pref_code, '国土数値情報 医療機関', area.city_code,
        m.institution_name, m.address, null, '医療機関(' || m.medical_class || ')', null,
        st_y(m.geometry), st_x(m.geometry), false, 'CC-BY-4.0'
    from nlftp.facility.medical_institutions as m
    join {{ poi_area() }} as area on st_contains(area.geometry, m.geometry)
    union all
    select
        'facility_list', 'facility_list', 'public_nlftp', left(city_code, 2), '国土数値情報 市区町村役場等及び公的集会施設',
        city_code, facility_name, address, null, '公共施設(' || facility_class || ')', null,
        st_y(geometry), st_x(geometry), false, 'CC-BY-4.0'
    from nlftp.facility.public_facilities
    where left(city_code, 2) in ({{ poi_codes() }})
    union all
    -- 区市町村が公開した公共施設一覧（自治体標準オープンデータセット）。座標のある行を載せ、位置で区市町村を決める。
    -- 東京都の行は metro_tokyo.ods.public_facilities から読むので、ここでは読まない
    select
        'facility_list', 'facility_list', 'public', area.pref_code, '区市町村 公共施設一覧', area.city_code,
        f.name, f.address, f.phone, '公共施設', f.national_key, f.lat, f.lon, false, 'CC-BY-4.0'
    from (
        select national_key, "名称" as name, nullif("所在地_連結表記", '') as address, nullif("電話番号", '') as phone,
            try_cast("緯度" as double) as lat, try_cast("経度" as double) as lon
        from municipal_public_facility.ods.public_facility
        where "名称" <> ''
    ) as f
    join {{ poi_area() }} as area on st_contains(area.geometry, st_point(f.lon, f.lat))
    where area.pref_code <> '13' and f.lat between 20 and 46 and f.lon between 122 and 154
    union all
    -- 国土数値情報の福祉施設。介護サービス・障害福祉サービスの事業所の一覧に載る種類は除く
    select
        'facility_list', 'facility_list', 'welfare', left(city_code, 2), '国土数値情報 福祉施設', city_code,
        -- 住所は一覧のまま（市区町村名を省いた所在地）。場所検索の場所の ID がこの住所から作られる
        institution_name, address, null,
        '福祉施設(' || coalesce(minor_class, middle_class) || ')', null, st_y(geometry), st_x(geometry),
        coalesce(position_accuracy_code <> 1, false), 'CC-BY-4.0'
    from nlftp.facility.welfare_facilities
    where left(city_code, 2) in ({{ poi_codes() }})
      and middle_class not in (
          '介護保険等の施設', '老人デイサービスセンター', '老人短期入所施設',
          '障害者サービス施設', '障害者支援施設', '児童発達支援センター', '障害児入所施設'
      )
    union all
    select
        'facility_list', 'facility_list', 'real_estate', p.pref_code,
        '国土交通省 建設業者・宅建業者等企業情報検索システム', null, b.name, b.address,
        null, '宅地建物取引業者', b.license_code, null, null, false, 'JP-PDL-1.0'
    from etsuran.real_estate.broker as b
    join {{ poi_prefecture() }} as p on b.address like p.prefecture || '%'
),
-- 介護サービス事業所・障害福祉サービス等事業所を運営する法人の法人番号。事業所番号ごとに 1 つに決まるものだけを使う
list_legal_entity as (
    select 'care' as list_group, establishment_number, min(legal_entity_number) as legal_entity_number
    from mhlw.long_term_care.establishments
    where {{ is_legal_entity_number('legal_entity_number') }}
    group by establishment_number
    having count(distinct legal_entity_number) = 1
    union all
    select 'disability', establishment_number, min(legal_entity_number)
    from mhlw.disability_welfare.establishments
    where {{ is_legal_entity_number('legal_entity_number') }}
    group by establishment_number
    having count(distinct legal_entity_number) = 1
)
{% if tokyo %}
select w.* exclude (city_name), '13' as pref_code, m.city_code
from wards as w
left join municipality as m on m.pref_code = '13' and m.city_name = w.city_name
union all by name
select *, '13' as pref_code from tama
union all by name
select *, '13' as pref_code from tokyo_sanitation
union all by name
select *, cast(null as varchar) as name_city_code, cast(null as varchar) as building from tokyo_list
union all by name
{% endif %}
{% if others %}
select c.* exclude (prefecture, city_name), p.pref_code, m.city_code as name_city_code
from cities as c
join prefecture as p using (prefecture)
left join municipality as m on m.pref_code = p.pref_code and m.city_name = c.city_name
union all by name
{% endif %}
select r.* exclude (prefecture, city_name), p.pref_code, cast(null as varchar) as name_city_code
from mhlw as r
join prefecture as p using (prefecture)
union all by name
select r.* exclude (prefecture, city_name), p.pref_code, cast(null as varchar) as name_city_code
from sanitation_lists as r
join prefecture as p using (prefecture)
union all by name
-- 東京都の台帳が無い範囲でも列をそろえる（building は環境衛生の台帳だけにある）
select f.*, cast(null as varchar) as name_city_code, cast(null as varchar) as building, e.legal_entity_number
from facility_list as f
left join list_legal_entity as e on e.list_group = f.list_group and e.establishment_number = f.license_no
