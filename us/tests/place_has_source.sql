{# 実在の出典が 1 つ以上ある #}
select poi_id from {{ ref('places') }} where existence_source_count = 0
