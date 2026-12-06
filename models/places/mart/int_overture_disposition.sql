{# 台帳の店と対応の付かない Overture の行を、place に map_only として載せるか、place_excluded に除外の理由を付けて残すか。
   1 行が Overture の行 1 つ。exclude_reason が NULL の行を place に載せる。理由は上から順に当てはめる。
   - unattended / no_industry / out_of_city / duplicate / low_confidence: 行だけで決まる理由（int_overture_store）。
     Overture のデータセットが重複とした行（duplicate）は、重複の元の行が載る poi_id を duplicate_of に持つ
   - duplicate: 台帳の店・AllThePlaces の店・別の Overture の行と同じ店の重複（int_overture_duplicate）
   - closed_signal: 閉店の手がかりがある（int_overture_store の has_closed_signal）
   - not_in_official_list: 公式の店舗一覧が全店を載せているチェーン（reference/places/complete_chains.csv）の名前なのに、
     AllThePlaces のそのブランドの店と対応が付かず、300m 以内にそのブランドの店が無い。閉店した店か、位置のずれた二重の点。
     範囲の都道府県で、AllThePlaces のそのブランドの店が名前の当たる Overture の行の半分に満たないときは、
     一覧の取得が欠けたとみて当てはめない #}

with store as (
    select s.*
    from {{ ref('int_overture_store') }} as s
    where s.overture_id not in (select overture_id from {{ ref('int_registry_overture') }})
),

dup as (
    select * from {{ ref('int_overture_duplicate') }}
),

-- Overture のデータセットが重複とした行の、元の行が載る poi_id。元の行も重複なら、そのまとめ先。
-- 元の行が範囲の都道府県の外にあるときは、載る先が無いので NULL
overture_dup_target as (
    select
        s.overture_id,
        coalesce(r.poi_id, d.duplicate_of, case when t.overture_id is not null then md5('overture:' || t.overture_id) end)
            as duplicate_of
    from store as s
    left join {{ ref('int_registry_overture') }} as r on r.overture_id = s.overture_duplicate_of
    left join dup as d on d.overture_id = s.overture_duplicate_of
    left join {{ ref('int_overture_store') }} as t on t.overture_id = s.overture_duplicate_of
    where s.pre_exclude_reason = 'duplicate'
),

chain as (
    select * from read_csv('reference/places/complete_chains.csv', header = true, all_varchar = true)
),

-- 全店の一覧があるチェーンの名前の行
chain_row as (
    select s.overture_id, c.spider, c.brand, o.latitude, o.longitude
    from store as s
    join {{ ref('stg_overture') }} as o on o.id = s.overture_id
    join chain as c
        on regexp_matches(coalesce(o.name_norm, ''), c.name_pattern)
        and (c.exclude_pattern is null or not regexp_matches(o.name_norm, c.exclude_pattern))
),

chain_atp as (
    select a.spider, a.brand, a.lat, a.lon, floor(a.lat / 0.002)::int as cell_y, floor(a.lon / 0.0025)::int as cell_x
    from {{ ref('stg_alltheplaces') }} as a
    join chain as c using (spider, brand)
),

-- 一覧が欠けずに取れているブランド
chain_complete as (
    select c.spider, c.brand
    from chain as c
    where (select count(*) from chain_atp as a where a.spider = c.spider and a.brand = c.brand)
        >= 0.5 * (select count(*) from chain_row as r where r.spider = c.spider and r.brand = c.brand)
),

chain_row_cell as (
    select r.overture_id, floor(r.latitude / 0.002)::int + dy as cell_y, floor(r.longitude / 0.0025)::int + dx as cell_x
    -- 300m まで拾うので、隣の 2 つ先のセルまで見る（1 セルは約 220m）
    from chain_row as r, range(-2, 3) as y(dy), range(-2, 3) as x(dx)
),

-- 300m 以内に同じブランドの店がある行
chain_near as (
    select distinct r.overture_id
    from chain_row_cell as c
    join chain_row as r using (overture_id)
    join chain_atp as a
        on a.spider = r.spider and a.brand = r.brand and a.cell_y = c.cell_y and a.cell_x = c.cell_x
    where {{ distance_m('a.lat', 'a.lon', 'r.latitude', 'r.longitude') }} <= 300
),

not_in_list as (
    select distinct r.overture_id
    from chain_row as r
    join chain_complete using (spider, brand)
    where r.overture_id not in (select overture_id from {{ ref('int_alltheplaces_match') }})
        and r.overture_id not in (select overture_id from chain_near)
)

select
    s.overture_id,
    md5('overture:' || s.overture_id) as poi_id,
    s.city_code,
    s.industry_code,
    s.category_group,
    case
        when s.pre_exclude_reason is not null then s.pre_exclude_reason
        when d.overture_id is not null then 'duplicate'
        when s.has_closed_signal then 'closed_signal'
        when n.overture_id is not null then 'not_in_official_list'
    end as exclude_reason,
    case
        when s.pre_exclude_reason = 'duplicate' then t.duplicate_of
        when s.pre_exclude_reason is null then d.duplicate_of
    end as duplicate_of,
    case when s.pre_exclude_reason is null then d.duplicate_rule end as duplicate_rule,
    case when s.pre_exclude_reason is null then d.duplicate_distance_m end as duplicate_distance_m,
    s.overture_exclude_reason
from store as s
left join dup as d using (overture_id)
left join overture_dup_target as t using (overture_id)
left join not_in_list as n using (overture_id)
