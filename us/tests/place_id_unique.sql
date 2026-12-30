{# poi_id は 1 行に 1 つ #}
select poi_id from {{ ref('places') }} group by 1 having count(*) > 1
