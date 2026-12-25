{# 店・施設と、出典での ID の対応。1 行が、places の 1 行に結び付いた出典の ID 1 つ。
   places の列（overture_id・foursquare_place_id・alltheplaces_id・wikidata_id・list_source と list_code）と、
   places の行の重複としてまとめた Overture の行（excluded_places の duplicate）から作る。新しい突き合わせはしない。
   出典の ID から店を引くので、source・source_id の順に並べる #}

with place_id as (
    select poi_id, 'overture' as source, overture_id as source_id, false as is_merged_duplicate
    from {{ ref('places') }}
    where overture_id is not null
    union all
    select poi_id, 'foursquare', foursquare_place_id, false
    from {{ ref('places') }}
    where foursquare_place_id is not null
    union all
    select poi_id, 'alltheplaces', alltheplaces_id, false
    from {{ ref('places') }}
    where alltheplaces_id is not null
    union all
    select poi_id, 'wikidata', wikidata_id, false
    from {{ ref('places') }}
    where wikidata_id is not null
    union all
    select poi_id, list_source, list_code, false
    from {{ ref('places') }}
    where list_code is not null
),

duplicate_id as (
    select e.duplicate_of as poi_id, 'overture' as source, e.overture_id as source_id, true as is_merged_duplicate
    from {{ ref('excluded_places') }} as e
    where e.exclude_reason = 'duplicate'
      and e.overture_id is not null
      and e.duplicate_of in (select poi_id from {{ ref('places') }})
)

select poi_id, source, source_id, is_merged_duplicate
from (
    select * from place_id
    union all
    select * from duplicate_id
)
order by source, source_id, poi_id
