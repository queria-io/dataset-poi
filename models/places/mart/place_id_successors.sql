{# 前の poi_id から今の poi_id への対応。1 行が、places から無くなった poi_id と、同じ出典の ID を持つ今の店 1 つの組。
   前のビルドの place_source_ids と今の place_source_ids を source・source_id で結合して作る。名称と位置では対応させない。
   前のビルドまでの行は、対応先の poi_id がまた変わったら今の poi_id に付け替え、どの行も今の places の店を指すようにする。
   書き直す前の公開中の表は stg_place_id_successors_previous が読む #}

with place as (
    select poi_id from {{ ref('places') }}
),

-- Wikidata の項目は突き合わせで付けたもので、店そのものの ID ではないので使わない
step as (
    select p.poi_id as previous_poi_id, c.poi_id, list_sort(list(distinct p.source)) as sources
    from {{ ref('stg_place_source_ids_previous') }} as p
    inner join {{ ref('place_source_ids') }} as c using (source, source_id)
    where p.source <> 'wikidata'
      and not p.is_merged_duplicate
      and p.poi_id not in (select poi_id from place)
    group by p.poi_id, c.poi_id
),

carried as (
    select
        p.previous_poi_id,
        coalesce(s.poi_id, p.poi_id) as poi_id,
        list_sort(list_distinct(list_concat(p.sources, coalesce(s.sources, [])))) as sources,
        p.changed_at
    from {{ ref('stg_place_id_successors_previous') }} as p
    left join step as s on s.previous_poi_id = p.poi_id
),

successor as (
    select previous_poi_id, poi_id, sources, changed_at from carried
    union all
    select previous_poi_id, poi_id, sources, (select built_at from {{ ref('int_build_time') }}) from step
),

merged as (
    select
        previous_poi_id,
        poi_id,
        list_sort(list_distinct(flatten(list(sources)))) as sources,
        min(changed_at) as changed_at
    from successor
    where poi_id in (select poi_id from place)
      -- 前の poi_id が places に戻ったら、対応は要らない
      and previous_poi_id not in (select poi_id from place)
    group by previous_poi_id, poi_id
)

select
    previous_poi_id,
    poi_id,
    sources,
    count(*) over (partition by previous_poi_id) = 1 as is_unique,
    changed_at
from merged
order by previous_poi_id, poi_id
