{# どの店にも出典の ID がある #}
select poi_id from {{ ref('places') }} where poi_id not in (select poi_id from {{ ref('place_source_ids') }})
union all
select poi_id from {{ ref('place_source_ids') }} where poi_id not in (select poi_id from {{ ref('places') }})
