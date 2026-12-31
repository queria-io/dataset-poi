{# Overture の行ごとに、同じ店とみなす一覧の店を 1 つ選ぶ。一覧の座標が地図から取ったものなら、距離は空にする #}

with pair as (
    {{ pairs(ref('int_overture'), 'overture_id', ref('int_registry'), 'registry_id') }}
)
select p.a_id as overture_id, s.store_id, p.match_rule, p.rule_rank, case when not r.has_map_location then p.distance_m end as distance_m, p.name_similarity
from pair as p
join {{ ref('int_registry_store') }} as s on s.registry_id = p.b_id
join {{ ref('int_registry') }} as r on r.registry_id = p.b_id
qualify row_number() over (partition by p.a_id order by p.rule_rank, p.name_similarity desc, p.distance_m, s.store_id) = 1
