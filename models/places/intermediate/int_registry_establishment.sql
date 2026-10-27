{# 台帳の許可を店ごとにまとめる。同じ区市町村で、名称（name_norm）と住所（町名と番地）が同じ行を 1 店とする。
   同じ店が業種ごと・更新ごとに複数の許可を持つので、許可の数ではなく店の数で数えるため。
   飲食店営業（旧法の喫茶店営業を含む）の許可だけを残し、集団給食と自動車（キッチンカー）を除く。
   渋谷区は業種が空なので、届出を除いた許可をすべて残す（菓子製造業などの許可が混ざる）。
   有効期限の列が無い台帳（世田谷区・品川区・多摩）は、載っている許可を有効とみなす。 #}

with permit as (
    select
        *,
        case
            when business_type is null then permit_type = '許可'
            else (business_type like '飲食店営業%' or business_type like '喫茶店営業%')
                and business_type not like '%集団給食%'
                and business_type not like '%自動車%'
        end as is_food_service,
        expire_date is null or expire_date >= current_date as is_valid,
        coalesce(address_town || ':' || array_to_string(address_numbers, '-'), address, '') as address_key
    from {{ ref('raw_registry') }}
    where city_code is not null and name_norm is not null
),

establishment as (
    select
        md5(concat_ws('|', city_code, name_norm, address_key)) as establishment_id,
        city_code,
        any_value(city_name) as city_name,
        mode(name) as name,
        mode(address) as address,
        mode(phone) filter (where phone_key is not null) as phone,
        mode(phone_key) as phone_key,
        -- 座標が細かい行の座標を採る
        arg_min(struct_pack(lat, lon, is_coarse_location), is_coarse_location::int) filter (where lat is not null) as location,
        bool_or(is_valid) as is_valid,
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
    where is_food_service
    group by city_code, name_norm, address_key
)

select
    * exclude (location),
    location.lat as lat,
    location.lon as lon,
    coalesce(location.is_coarse_location, false) as is_coarse_location
from establishment
