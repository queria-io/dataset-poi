{# 台帳の店と対応の付かない Overture の行を、place に unverified として載せるか、place_excluded に除外の理由を付けて残すか。
   1 行が Overture の行 1 つ。exclude_reason が NULL の行を place に載せる。理由は上から順に当てはめる。
   - unattended / no_industry / out_of_city / duplicate / low_confidence: 行だけで決まる理由（int_overture_store）。
     Overture のデータセットが重複とした行（duplicate）は、重複の元の行が載る poi_id を duplicate_of に持つ
   - duplicate: 台帳の店・AllThePlaces の店・別の Overture の行と同じ店の重複（int_overture_duplicate）
   - closed_signal: Overture が閉店（operating_status = permanently_closed）としているか、Web サイトのドメインが
     引けないかトップページが 404・410 で（int_website_check の website_gone）、AllThePlaces の店とも対応が付かない #}

with store as (
    select s.*
    from {{ ref('int_overture_store') }} as s
    where s.overture_id not in (select overture_id from {{ ref('int_registry_overture') }})
),

dup as (
    select * from {{ ref('int_overture_duplicate') }}
),

-- Overture のデータセットが重複とした行の、元の行が載る poi_id。元の行も重複なら、そのまとめ先。
-- 元の行が台帳のある区市町村の外にあるときは、載る先が無いので NULL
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
        when o.operating_status = 'permanently_closed'
            or (w.website_gone and a.alltheplaces_id is null) then 'closed_signal'
    end as exclude_reason,
    case
        when s.pre_exclude_reason = 'duplicate' then t.duplicate_of
        when s.pre_exclude_reason is null then d.duplicate_of
    end as duplicate_of,
    case when s.pre_exclude_reason is null then d.duplicate_rule end as duplicate_rule,
    case when s.pre_exclude_reason is null then d.duplicate_distance_m end as duplicate_distance_m,
    s.overture_exclude_reason
from store as s
join {{ ref('raw_overture') }} as o on o.id = s.overture_id
left join dup as d using (overture_id)
left join overture_dup_target as t using (overture_id)
left join {{ ref('int_website_check') }} as w using (overture_id)
left join {{ ref('int_alltheplaces_match') }} as a using (overture_id)
