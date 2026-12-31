{# Overture Maps の範囲の中の行に、郡・業種と照合のキーを足す。業種は問わず、一覧の店との照合に使う #}

select
    p.id as overture_id,
    p.name,
    p.basic_category,
    p.taxonomy_primary,
    p.confidence,
    p.operating_status,
    p.full_address,
    p.locality,
    {{ postal_key('p.postal_code') }} as postal_code,
    p.latitude,
    p.longitude,
    p.phones[1] as phone,
    p.websites[1] as website,
    list_distinct(list_filter([s.dataset for s in p.sources], lambda d: d not in ('Overture', 'Overture-signals'))) as source_datasets,
    list_distinct(list_filter([s.license for s in p.sources], lambda d: d is not null)) as source_licenses,
    c.county_code,
    {{ name_key('p.name') }} as name_key,
    {{ name_core('p.name') }} as name_core,
    {{ address_key('p.full_address', 'p.postal_code') }} as address_key,
    {{ phone_key('p.phones[1]') }} as phone_key,
    coalesce(
        {{ overture_industry_code('p.basic_category', 'p.taxonomy_primary') }},
        case when {{ has_other_trades('c.county_code') }} then {{ overture_other_code('p.basic_category', 'p.taxonomy_primary') }} end
    ) as industry_code
from {{ ref('stg_overture') }} as p
join {{ ref('stg_county') }} as c on st_contains(c.geometry, st_point(p.longitude, p.latitude))
