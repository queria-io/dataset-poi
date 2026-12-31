{# サンフランシスコ市とシアトル市の事業者の一覧のうち、地図の店と同じ店とみなせるもの。サンフランシスコ市の飲食店と食料品店は、許可を持つものを food から使うので除く。
   一覧は自宅や事務所も含み、書かれた業種も本人の申告なので、地図にも載っているものだけを店として使う。
   地図の 1 行に一覧の複数の行が対応するときは、最も近いものだけを使う。
   シアトル市の一覧には座標が無いので、対応する地図の行の座標を照合に使う（has_map_location） #}
{{ config(materialized = 'ephemeral') }}

with business as (
    select 'sf_businesses' as source, '06075' as county_code, *, {{ sf_business_url('source_id') }} as source_url
    from {{ ref('stg_sf_registered_business') }}
    where source_id not in (select source_id from {{ ref('stg_sf_businesses') }})
    union all by name
    select 'seattle_businesses' as source, '53033' as county_code, *, {{ seattle_business_url('source_id') }} as source_url
    from {{ ref('stg_seattle_registered_business') }}
),
pair as (
    {{ pairs('business', 'source_id', ref('int_overture'), 'overture_id', on='a.county_code = b.county_code', phone=false) }}
),
best as (
    select p.*, o.latitude as map_latitude, o.longitude as map_longitude
    from pair as p join {{ ref('int_overture') }} as o on o.overture_id = p.b_id
    where o.industry_code is not null and o.operating_status is distinct from 'permanently_closed'
        and (o.county_code <> '06075' or o.industry_code not in {{ food_codes() }})
    qualify row_number() over (partition by p.b_id order by p.rule_rank, p.name_similarity desc, p.distance_m, p.a_id) = 1
)
select
    source, source_id, name, full_address, county_code, postal_code,
    coalesce(latitude, map_latitude) as latitude,
    coalesce(longitude, map_longitude) as longitude,
    source = 'seattle_businesses' as has_map_location,
    source_url,
    true as is_listed
from business
join best on a_id = source_id
qualify row_number() over (partition by source, source_id order by rule_rank, name_similarity desc, distance_m, b_id) = 1
