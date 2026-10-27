{# 台帳の許可を店ごとにまとめる。同じ区市町村で、名称（name_norm）と住所（町名と番地）が同じ行を 1 店とする。
   同じ店が業種ごと・更新ごとに複数の許可を持つので、許可の数ではなく店の数で数えるため。
   飲食店営業の許可だけを残す（どの許可を残すか、有効とみなすかは int_registry_permit にある）。 #}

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
    group by establishment_id, city_code, name_norm
)

select
    * exclude (location),
    location.lat as lat,
    location.lon as lon,
    coalesce(location.is_coarse_location, false) as is_coarse_location
from establishment
