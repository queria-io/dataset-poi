{# 店ごとの、同じ店とみなした出典の行のうちいちばん早く載った日。遅くともこの日には店があったことを表す。
   - foursquare: int_place_foursquare が対応させた行の登録日（date_created）
   - overture: overture_id の行が GERS の台帳で初めて現れたリリース（台帳は 2025-06-25 から）
   - alltheplaces: alltheplaces_id の施設（ID が変わったものを含む）が履歴で初めて現れた実行
   同じ日なら foursquare・overture・alltheplaces の順に採る #}

with listed as (
    select poi_id, foursquare_created_on as listed_on, 'foursquare' as source, 1 as source_order
    from {{ ref('int_place_foursquare') }}
    where foursquare_created_on is not null
    union all
    select p.poi_id, o.first_seen_on, 'overture', 2
    from {{ ref('int_place_all') }} as p
    join {{ ref('stg_overture') }} as o on o.id = p.overture_id
    where o.first_seen_on is not null
    union all
    select p.poi_id, h.first_seen_on, 'alltheplaces', 3
    from {{ ref('int_place_all') }} as p
    join {{ ref('stg_alltheplaces_history') }} as h on h.place_id = p.alltheplaces_id
)
select
    poi_id,
    min(listed_on) as first_listed_on,
    arg_min(source, (listed_on, source_order)) as first_listed_source
from listed
group by poi_id
