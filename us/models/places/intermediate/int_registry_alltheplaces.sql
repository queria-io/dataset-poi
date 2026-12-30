{# AllThePlaces の店ごとに、同じ店とみなす一覧の店を 1 つ選ぶ #}

with pair as (
    {{ pairs(alltheplaces_names(), 'alltheplaces_id', ref('int_registry'), 'registry_id') }}
)
select p.a_id as alltheplaces_id, s.store_id, p.match_rule, p.rule_rank, p.distance_m, p.name_similarity
from pair as p
join {{ ref('int_registry_store') }} as s on s.registry_id = p.b_id
qualify row_number() over (partition by p.a_id order by p.rule_rank, p.name_similarity desc, p.distance_m, s.store_id) = 1
