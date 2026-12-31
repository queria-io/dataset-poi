{# 一覧どうしの同じ店を 1 つにまとめる。市か郡の一覧、州の食料品店、SNAP、サンフランシスコ市のほかの業種の登録の順に優先し、後の一覧の店を前の一覧の店に付ける。
   市の一覧は店の持ち主が替わると番号が替わり、しばらく両方が載るので、同じ一覧の中でも住所と名前が同じ行はまとめる。
   store_id はまとめた先の店の registry_id #}

with recursive pair as (
    {{ pairs(ref('int_registry'), 'registry_id', ref('int_registry'), 'registry_id', on='a.source_rank > b.source_rank', phone=false) }}
    union all
    select a.registry_id, b.registry_id, 0, 'address', 0, 1
    from {{ ref('int_registry') }} as a
    join {{ ref('int_registry') }} as b
        on a.source = b.source and a.address_key = b.address_key and a.name_key = b.name_key and a.registry_rank > b.registry_rank
),
parent as (
    select a_id, b_id
    from pair join {{ ref('int_registry') }} as r on r.registry_id = b_id
    qualify row_number() over (partition by a_id order by r.source_rank, rule_rank, name_similarity desc, distance_m, r.registry_rank) = 1
),
root as (
    select registry_id, registry_id as store_id from {{ ref('int_registry') }}
    union
    select r.registry_id, p.b_id from root as r join parent as p on p.a_id = r.store_id
)
select registry_id, store_id
from root
where store_id not in (select a_id from parent)
