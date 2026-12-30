{# ニューヨーク市の飲食店を 1 行 1 店に。1900-01-01 はまだ検査を受けていないことを表す #}

select
    'nyc_restaurants' as source,
    camis as source_id,
    any_value(trim(dba)) as name,
    any_value(cuisine_description) as category,
    any_value(regexp_replace(trim(concat_ws(' ', nullif(building, '0'), street)), '\s+', ' ', 'g')) as full_address,
    any_value(case boro when 'Manhattan' then '36061' when 'Brooklyn' then '36047' when 'Queens' then '36081' when 'Bronx' then '36005' when 'Staten Island' then '36085' end) as county_code,
    any_value(zipcode) as postal_code,
    nullif(any_value(latitude)::double, 0) as latitude,
    nullif(any_value(longitude)::double, 0) as longitude,
    any_value(nullif(regexp_replace(phone, '\D', '', 'g'), '')) as phone,
    max(inspection_date::date) filter (where inspection_date >= '1900-01-02') as last_inspected_date,
    'https://data.cityofnewyork.us/resource/43nn-pn8j.json?camis=' || camis as source_url
from {{ ref('raw_nyc_restaurants') }}
where dba is not null
group by camis
