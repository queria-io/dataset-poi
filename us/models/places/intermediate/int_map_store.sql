{# 一覧に無い Overture の対象の業種の店と AllThePlaces の店を、同じ店ごとにまとめる。
   公式の店舗一覧、出典の新しさと確からしさの順に代表を選び、ほかの行を代表に付ける。
   同じ建物で似た名前を使うカフェと美容室のような組は、名前が同じときだけまとめる #}

with recursive item as (
    select 'overture:' || overture_id as item_id,
        1 + (operating_status is distinct from 'open')::int + (not list_contains(source_datasets, 'meta'))::int as source_rank,
        confidence, latitude, longitude, full_address, name_key, name_core, address_key, phone_key,
        industry_code not in {{ food_codes() }} as is_other
    from {{ ref('int_overture') }}
    where (industry_code in {{ food_codes() }} or ({{ has_other_trades('county_code') }} and industry_code is not null))
        and operating_status is distinct from 'permanently_closed'
        and overture_id not in (select overture_id from {{ ref('int_registry_overture') }})
    union all
    select 'alltheplaces:' || alltheplaces_id, 0, 1, latitude, longitude, full_address, name_key, name_core, address_key, phone_key,
        industry_code not in {{ food_codes() }}
    from {{ ref('int_alltheplaces') }}
    where alltheplaces_id not in (select alltheplaces_id from {{ ref('int_registry_alltheplaces') }})
),
ranked as (
    select *, row_number() over (order by source_rank, confidence desc, item_id) as item_rank from item
),
pair as (
    {{ pairs('ranked', 'item_id', 'ranked', 'item_id', on='a.item_rank > b.item_rank and (a.is_other = b.is_other or a.name_key = b.name_key)') }}
),
parent as (
    select p.a_id, p.b_id
    from pair as p join ranked as r on r.item_id = p.b_id
    qualify row_number() over (partition by p.a_id order by r.item_rank) = 1
),
root as (
    select item_id, item_id as store_id from ranked
    union
    select r.item_id, p.b_id from root as r join parent as p on p.a_id = r.store_id
)
select item_id, store_id
from root
where store_id not in (select a_id from parent)
