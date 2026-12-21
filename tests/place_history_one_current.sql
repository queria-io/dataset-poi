{# 1 つの店の今の状態（valid_to が NULL）は 1 行まで。期間は前後に重ならない #}
select poi_id
from {{ ref('place_history') }}
group by poi_id
having count(*) filter (where valid_to is null) > 1
union all
select poi_id
from (
    select poi_id, valid_to, lead(valid_from) over (partition by poi_id order by valid_from) as next_from
    from {{ ref('place_history') }}
)
where next_from is not null and (valid_to is null or next_from < valid_to)
union all
select poi_id from {{ ref('place_history') }} where valid_to <= valid_from
