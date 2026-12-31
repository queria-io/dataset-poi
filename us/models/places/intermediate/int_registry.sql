{# 今の一覧に載っている店。市場・移動販売・卸・共同購入は店でないので除く #}

with listed as (
    select *, false as is_other from {{ ref('int_establishment') }}
    union all by name
    select *, true as is_other from {{ ref('int_registered_business') }}
)
select
    source || ':' || source_id as registry_id,
    source,
    source_id,
    case
        when is_other then 4
        when source in ('nyc_restaurants', 'la_food_facilities', 'sf_businesses') then 1
        when source = 'ny_food_stores' then 2
        else 3
    end as source_rank,
    name,
    category,
    full_address,
    county_code,
    {{ postal_key('postal_code') }} as postal_code,
    latitude,
    longitude,
    coalesce(has_map_location, false) as has_map_location,
    phone,
    last_inspected_date,
    authorized_date,
    source_url,
    row_number() over (order by source_rank, last_inspected_date desc nulls last, source_id) as registry_rank,
    {{ name_key('name') }} as name_key,
    {{ name_core('name') }} as name_core,
    {{ address_key('full_address', 'postal_code') }} as address_key,
    {{ phone_key('phone') }} as phone_key,
    case
        when source = 'nyc_restaurants' or category like 'RESTAURANT (%' then '7225'
        when source = 'snap_retailers' then {{ snap_industry_code('category') }}
        else industry_code
    end as industry_code
from listed
where is_listed
    and coalesce(category, '') not in ('Farmers'' Market', 'Farmers and Markets', 'Delivery Route', 'Food Buying Co-op', 'Wholesaler', 'Military Commissary')
