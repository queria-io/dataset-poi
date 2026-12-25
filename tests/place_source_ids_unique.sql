{# place_source_ids は、店・出典の種類・出典の ID の組で一意 #}
select poi_id, source, source_id, count(*) as n
from {{ ref('place_source_ids') }}
group by all
having count(*) > 1
