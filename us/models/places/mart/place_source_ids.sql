{# 店と、出典での ID の対応。同じ店にまとめた行の ID もすべて持つ #}

with store as (
    select 'registry:' || store_id as store_key, split_part(registry_id, ':', 1) as source, split_part(registry_id, ':', 2) as source_id
    from {{ ref('int_registry_store') }}
    union all
    select 'registry:' || store_id, 'overture', overture_id from {{ ref('int_registry_overture') }}
    union all
    select 'registry:' || store_id, 'alltheplaces', alltheplaces_id from {{ ref('int_registry_alltheplaces') }}
    union all
    select store_id, split_part(item_id, ':', 1), substr(item_id, strpos(item_id, ':') + 1) from {{ ref('int_map_store') }}
)
select md5(store_key) as poi_id, source, source_id
from store
order by source, source_id
