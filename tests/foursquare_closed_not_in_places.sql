{# 地図データだけの店に、Overture が Foursquare から取り込んだ行で Foursquare が閉店としているものが無い #}
select p.poi_id, f.foursquare_closed_on
from {{ ref('int_place_all') }} as p
join {{ ref('int_place_foursquare') }} as f using (poi_id)
join {{ ref('stg_overture') }} as o on o.id = p.overture_id
where p.publish_basis = 'map_data'
    and f.foursquare_closed_on is not null
    and list_contains(string_split(o.source_datasets, ', '), 'Foursquare')
