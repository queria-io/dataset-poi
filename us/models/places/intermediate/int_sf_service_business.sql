{# サンフランシスコ市の事業者の登録のうち、地図の美容・クリーニング・自動車修理・歯科の店と同じ店とみなせるもの。
   登録は自宅や事務所も含み、書かれた業種も本人の申告なので、地図にも載っているものだけを店として使う。
   地図の 1 行に登録が複数対応するときは、最も近いものだけを使う。 #}
{{ config(materialized = 'ephemeral') }}

with business as (
    select * from {{ ref('stg_sf_registered_business') }}
    where source_id not in (select source_id from {{ ref('stg_sf_businesses') }})
),
pair as (
    {{ pairs('business', 'source_id', ref('int_overture'), 'overture_id', phone=false) }}
)
select
    'sf_businesses' as source,
    source_id,
    name,
    full_address,
    '06075' as county_code,
    postal_code,
    latitude,
    longitude,
    {{ sf_business_url('source_id') }} as source_url,
    true as is_listed
from business
where source_id in (
    select p.a_id
    from pair as p join {{ ref('int_overture') }} as o on o.overture_id = p.b_id
    where o.industry_code in ('6212', '8111', '8121', '8123') and o.operating_status is distinct from 'permanently_closed'
    qualify row_number() over (partition by p.b_id order by p.rule_rank, p.name_similarity desc, p.distance_m, p.a_id) = 1
)
