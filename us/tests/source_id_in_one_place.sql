{# 出典の ID は 1 つの店だけに付く #}
select source, source_id from {{ ref('place_source_ids') }} group by all having count(*) > 1
