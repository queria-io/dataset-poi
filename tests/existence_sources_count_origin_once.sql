{# Overture が Foursquare・AllThePlaces から取り込んだ行を、取り込み元と overture の 2 票に数えていない #}
select f.poi_id, f.existence_sources, o.source_datasets
from {{ ref('int_place_foursquare') }} as f
join {{ ref('int_place_all') }} as p using (poi_id)
join {{ ref('stg_overture') }} as o on o.id = p.overture_id
where list_contains(f.existence_sources, 'overture')
    and (
        contains(o.source_datasets, 'Foursquare')
        or (contains(o.source_datasets, 'AllThePlaces') and list_contains(f.existence_sources, 'official_store_list'))
    )
