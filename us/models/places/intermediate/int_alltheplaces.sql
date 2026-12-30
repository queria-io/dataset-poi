{# AllThePlaces（各社の公式の店舗一覧）の、ニューヨーク市の飲食店と食料品店に、郡・業種と照合のキーを足す #}

select
    p.place_id as alltheplaces_id,
    coalesce(p.name, p.brand_name) as name,
    p.brand_name,
    p.brand_wikidata,
    p.branch,
    p.category,
    p.full_address,
    p.locality,
    {{ postal_key('p.postal_code') }} as postal_code,
    p.latitude,
    p.longitude,
    p.phone,
    p.website,
    p.opening_hours,
    p.source_url,
    c.county_code,
    {{ name_key('p.brand_name') }} as name_key,
    {{ name_core('p.brand_name') }} as name_core,
    {{ address_key('p.full_address', 'p.postal_code') }} as address_key,
    {{ phone_key('p.phone') }} as phone_key,
    {{ alltheplaces_industry_code('p.category') }} as industry_code
from {{ ref('stg_alltheplaces') }} as p
join {{ ref('stg_county') }} as c on st_contains(c.geometry, st_point(p.longitude, p.latitude))
where {{ alltheplaces_industry_code('p.category') }} is not null
