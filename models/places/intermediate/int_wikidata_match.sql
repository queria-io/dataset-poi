{# Wikidata の項目と、店（int_place_all）・店でない場所（int_landmark_candidate）の対応。名前（日本語のラベルか別名）が
   同じ形（name_key）で、300m 以内の組を採る。AED の行は相手にしない。項目にとっても行にとっても最も近い相手どうしの組だけを残す #}

with wikidata as (
    select wikidata_id, latitude, longitude, unnest(name_keys) as name_key
    from (select *, lat as latitude, lon as longitude from {{ ref('stg_wikidata') }})
),

target as (
    select 'place' as target, poi_id as target_key, {{ name_key('name') }} as name_key, latitude, longitude
    from {{ ref('int_place_all') }}
    -- 閉店した店に当てると、その項目が landmark にも載らなくなるので当てない
    where latitude is not null and status <> 'closed'
    union all
    select 'landmark', landmark_key, {{ name_key('name') }}, latitude, longitude
    from {{ ref('int_landmark_candidate') }}
    -- AED の名称は設置先の施設の名前なので当てない（設置先の施設に当てる）
    where source <> 'aed'
),

pair as (
    select w.wikidata_id, t.target, t.target_key,
        min({{ distance_m('w.latitude', 'w.longitude', 't.latitude', 't.longitude') }}) as distance_m
    from wikidata as w
    join target as t using (name_key)
    where abs(w.latitude - t.latitude) < 0.003 and abs(w.longitude - t.longitude) < 0.004
    group by all
    having distance_m <= 300
)

select wikidata_id, target, target_key, distance_m
from pair
qualify row_number() over (partition by wikidata_id order by distance_m, target, target_key) = 1
    and row_number() over (partition by target, target_key order by distance_m, wikidata_id) = 1
