{# 台帳の許可を店ごとにまとめる。同じ区市町村で、名称（name_norm）と住所（町名と番地）が同じ行を 1 店とする。
   同じ店が業種ごと・更新ごとに複数の許可を持つので、許可の数ではなく店の数で数えるため。
   店の許可・届出（is_store）だけを残す（どの許可を残すか、有効とみなすかは int_registry_permit にある）。
   industry_code は許可の産業分類（permit_industry_code）のうち、旅館 75 > 理美容・クリーニング 78 > 飲食店 76
   > 持ち帰り 77 > 食料品小売 58 の順で先のもの（飲食店がパンを焼けば菓子製造業の許可も持つ）。ただしコンビニか
   百貨店・総合スーパーの届出のある店は、店の中の調理で飲食店営業の許可を持っていても 58 にする。
   opened_on は店を開けた日とみなせる日。都の食品の台帳の新規の許可日と、環境衛生の台帳の確認・許可日のうち一番古いもの。
   営業者が替わったときも新規の許可になるので、その店を今の営業者が開けた日になる。
   更新の許可を持つ店は、新規の許可が台帳から消えていて開けた日がわからないので NULL にする。 #}

with permit as (
    select * from {{ ref('int_registry_permit') }}
),

establishment as (
    select
        establishment_id,
        city_code,
        any_value(city_name) as city_name,
        mode(name) as name,
        mode(address) as address,
        mode(phone) filter (where phone_key is not null) as phone,
        mode(phone_key) as phone_key,
        -- 座標が細かい行の座標を採る
        arg_min(struct_pack(lat, lon, is_coarse_location), is_coarse_location::int) filter (where lat is not null) as location,
        bool_or(is_valid) as is_valid,
        string_agg(distinct registry_kind, ', ' order by registry_kind) as registry_kinds,
        case
            when bool_or(permit_industry_code in ('75', '78')) then min(permit_industry_code) filter (
                where permit_industry_code in ('75', '78'))
            when bool_or(is_retail_chain) then '58'
            else arg_min(permit_industry_code, case permit_industry_code when '76' then 1 when '77' then 2 when '58' then 3 end)
        end as industry_code,
        string_agg(distinct application_type, ' / ' order by application_type) as application_types,
        case when count(*) filter (where application_type = '更新') = 0
            then min(permit_date) filter (where application_type = '新規' or registry_kind = 'sanitation')
        end as opened_on,
        case when count(*) filter (where application_type = '更新') = 0
            then arg_min(case when registry_kind = 'sanitation' then 'sanitation_permit' else 'food_permit_new' end,
                permit_date) filter (where application_type = '新規' or registry_kind = 'sanitation')
        end as opened_on_basis,
        mode(building) as building,
        count(*) as permit_count,
        count(*) filter (where is_valid) as valid_permit_count,
        string_agg(distinct business_type, ' / ' order by business_type) as business_types,
        max(permit_date) as permit_date_latest,
        max(expire_date) as expire_date_latest,
        max(source_as_of) as source_as_of,
        any_value(registry_source) as registry_source,
        string_agg(distinct source, ' / ' order by source) as registry_sources,
        string_agg(distinct license_id, ', ' order by license_id) as registry_license_ids,
        name_norm,
        any_value(name_core) as name_core,
        any_value(has_brand) as has_brand,
        any_value(name_bigrams) as name_bigrams,
        any_value(romaji_core) as romaji_core,
        any_value(name_romaji) as name_romaji,
        any_value(address_town) as address_town,
        any_value(address_numbers) as address_numbers,
        mode(address_text) as address_text
    from permit
    where is_store
    group by establishment_id, city_code, name_norm
)

select
    * exclude (location),
    location.lat as lat,
    location.lon as lon,
    coalesce(location.is_coarse_location, false) as is_coarse_location
from establishment
