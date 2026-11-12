{# 同じ店の重複とみなして別の行にまとめる Overture の行。1 行がまとめられる Overture の行 1 つで、まとめ先の poi_id を
   duplicate_of に持つ。
   まとめる相手（芯）は、台帳の店と対応の付いた行 > AllThePlaces の店と対応の付いた行 > 確からしさ（confidence）の高い行 の順に
   強く、自分より強い相手にだけまとめる。まとめる組は次のどれか。
   - registry: 台帳の店と同じ店とみなせる組（int_candidate_accepted）なのに、振り分けでその店に取られなかった行。
     まとめ先はその店
   - alltheplaces: AllThePlaces の同じ店と対応の付いた行どうし
   - phone: 電話番号が同じで、名称が同じ店のものとみなせて（name_same）200m 以内
   - name: 正規化した名称（name_norm、支店名まで含む）が同じで 100m 以内
   - registry_name: 支店名の無い Overture の点（名称が屋号 name_core だけ、4 文字以上）が台帳・一覧の店の名称（name_norm）の
     頭か末尾に当たるか、屋号だけの台帳・一覧の名称が Overture の名称の末尾に当たり、台帳・一覧の座標から 150m 以内
     （座標が町字の代表点までのものは使わない）。法人格の付いた一覧の名称
     （「医療法人社団 土方クリニック」と「土方クリニック」）と、支店名の無いチェーンの点（「ファミリーマート」と
     「ファミリーマート 日野駅前店」）をまとめる。産業分類の中分類が食い違う組はまとめない。名称が台帳の別の店にも
     当てはまるときは近い方にまとめる
   ただし AllThePlaces の別の店と対応の付いた行どうしと、台帳の別の店と対応の付いた行どうしはまとめない。
   相手が複数あれば一番強い相手を採り、相手もまとめられているときはその先までたどる。
   対象は範囲の都道府県の行のうち、台帳の店と対応の付いた行と、行だけで決まる除外の理由（int_overture_store）も
   閉店の手がかり（int_overture_disposition の closed_signal）も無い行。 #}

with match as (
    select establishment_id, role, merged_into from {{ ref('int_registry_match') }}
    union all by name
    select establishment_id, role, merged_into from {{ ref('int_ai_match') }}
),

-- 台帳の店が place に載るときの poi_id。まとめた店（merged）は取った店の行になる
reg_poi as (
    select
        r.establishment_id,
        md5('registry:' || coalesce(m.merged_into, r.establishment_id)) as poi_id
    from {{ ref('int_registry_establishment') }} as r
    left join match as m using (establishment_id)
    where r.is_valid or m.role = 'expired'
),

registry_used as (
    select overture_id, poi_id from {{ ref('int_registry_overture') }}
),

node as (
    select
        s.overture_id,
        coalesce(r.poi_id, md5('overture:' || s.overture_id)) as poi_id,
        r.poi_id is not null as is_registry,
        a.alltheplaces_id,
        case when r.poi_id is not null then 0 when a.alltheplaces_id is not null then 1 else 2 end as rank_class,
        coalesce(s.confidence, 0) as confidence,
        s.industry_code,
        o.name_norm,
        o.name_core,
        o.has_brand,
        o.name_bigrams,
        o.phone_keys,
        o.latitude,
        o.longitude
    from {{ ref('int_overture_store') }} as s
    join {{ ref('raw_overture') }} as o on o.id = s.overture_id
    left join registry_used as r using (overture_id)
    left join {{ ref('int_alltheplaces_match') }} as a using (overture_id)
    left join {{ ref('int_website_check') }} as w using (overture_id)
    -- 閉店の手がかりのある行（int_overture_disposition の closed_signal）は place に載らないので、まとめ先にしない
    where r.poi_id is not null
       or (s.pre_exclude_reason is null
           and not (coalesce(o.operating_status = 'permanently_closed', false) or (coalesce(w.website_gone, false) and a.alltheplaces_id is null)))
),

candidate as (
    select * from node where not is_registry
),

-- 名称の一方が他方を含む台帳・一覧の店。int_candidate_accepted で振り分けに残らなかった組を拾う
edge_registry_name as (
    select
        c.overture_id as src,
        p.poi_id as dst_poi,
        0 as dst_rank_class,
        1.0 as dst_confidence,
        null as dst_overture_id,
        {{ distance_m('c.latitude', 'c.longitude', 'r.lat', 'r.lon') }} as distance_m,
        'registry_name' as rule
    -- 約 200m 四方の格子 3×3 の中だけを結合する。範囲の条件だけの結合は全国では終わらない
    from candidate as c, range(-1, 2) as y(dy), range(-1, 2) as x(dx)
    join {{ ref('int_registry_establishment') }} as r
        on floor(r.lat / 0.002)::int = floor(c.latitude / 0.002)::int + dy
        and floor(r.lon / 0.0025)::int = floor(c.longitude / 0.0025)::int + dx
    join reg_poi as p using (establishment_id)
    where abs(c.latitude - r.lat) < 0.002 and abs(c.longitude - r.lon) < 0.0025
      and not r.is_coarse_location
      and c.has_brand and length(c.name_core) >= 4 and length(r.name_core) >= 4
      and (
          -- 支店名の無い Overture の点（名称が屋号だけ）が、台帳・一覧の名称の頭か末尾に当たる
          -- （「ファミリーマート」と「ファミリーマート 日野駅前店」、「土方クリニック」と「医療法人社団 土方クリニック」）
          (c.name_norm = c.name_core and (starts_with(r.name_norm, c.name_core) or ends_with(r.name_norm, c.name_core)))
          -- 台帳・一覧の名称（屋号だけ）が、Overture の名称の末尾に当たる（「三沢中学校」と「日野市立三沢中学校」）。
          -- 末尾に限るので「ローソン 日野市役所店」は「日野市役所」にまとめない
          or (r.name_norm = r.name_core and ends_with(c.name_norm, r.name_core))
      )
      -- 「ファミリーマート日野市立病院前店」を病院にまとめないよう、産業分類の食い違う組は外す
      and (r.industry_code is null or c.industry_code is null or r.industry_code = c.industry_code)
      and {{ distance_m('c.latitude', 'c.longitude', 'r.lat', 'r.lon') }} <= 150
),

edge_registry as (
    select
        c.overture_id as src,
        p.poi_id as dst_poi,
        0 as dst_rank_class,
        1.0 + a.score as dst_confidence,
        null as dst_overture_id,
        a.distance_m,
        'registry' as rule
    from candidate as c
    join {{ ref('int_candidate_accepted') }} as a using (overture_id)
    join reg_poi as p using (establishment_id)
),

node_phone as (
    select overture_id, unnest(phone_keys) as phone_key from node
),

near as (
    -- 電話番号が同じ組と、正規化した名称が同じ組。同じ値を持つ行どうしだけを結合する
    select
        c.overture_id as src,
        n.poi_id as dst_poi,
        n.rank_class as dst_rank_class,
        n.confidence as dst_confidence,
        n.overture_id as dst_overture_id,
        {{ distance_m('c.latitude', 'c.longitude', 'n.latitude', 'n.longitude') }} as distance_m,
        case when x.by_phone and {{ name_same('c.', 'n.') }} then 'phone' when c.name_norm = n.name_norm then 'name' end
            as rule
    from (
        select cp.overture_id as c_id, np.overture_id as n_id, true as by_phone
        from node_phone as cp
        join node_phone as np using (phone_key)
        where cp.overture_id in (select overture_id from candidate) and cp.overture_id <> np.overture_id
        union all
        -- 同じ名称の行は、約 200m 四方の格子 3×3 の中だけを結合する。チェーンの名称は全国で数万行あり、名称だけで結合すると
        -- 組が数十億になる
        select c.overture_id, n.overture_id, false
        from (
            select overture_id, name_norm, floor(latitude / 0.002)::int + dy as cell_y, floor(longitude / 0.0025)::int + dx as cell_x
            from candidate, range(-1, 2) as y(dy), range(-1, 2) as x(dx)
        ) as c
        join (
            select overture_id, name_norm, floor(latitude / 0.002)::int as cell_y, floor(longitude / 0.0025)::int as cell_x
            from node
        ) as n using (name_norm, cell_y, cell_x)
        where c.overture_id <> n.overture_id
    ) as x
    join candidate as c on c.overture_id = x.c_id
    join node as n on n.overture_id = x.n_id
    where abs(c.latitude - n.latitude) < 0.002 and abs(c.longitude - n.longitude) < 0.0025
      and not (c.alltheplaces_id is not null and n.alltheplaces_id is not null and c.alltheplaces_id <> n.alltheplaces_id)
),

-- AllThePlaces の同じ店の行は、離れていてもまとめる
same_store as (
    select
        c.overture_id as src,
        n.poi_id as dst_poi,
        n.rank_class as dst_rank_class,
        n.confidence as dst_confidence,
        n.overture_id as dst_overture_id,
        {{ distance_m('c.latitude', 'c.longitude', 'n.latitude', 'n.longitude') }} as distance_m,
        'alltheplaces' as rule
    from candidate as c
    join node as n on n.alltheplaces_id = c.alltheplaces_id and n.overture_id <> c.overture_id
),

edge as (
    select * from edge_registry
    union all
    select * from edge_registry_name
    union all
    select * from near
    where (rule = 'phone' and distance_m <= 200)
        or (rule = 'name' and distance_m <= 100)
    union all
    select * from same_store
),

-- 自分より強い相手だけを残し、一番強い相手を採る
best as (
    select e.src, md5('overture:' || e.src) as src_poi, e.dst_poi, e.rule, e.distance_m
    from edge as e
    join candidate as c on c.overture_id = e.src
    where e.dst_rank_class < c.rank_class
       or (e.dst_rank_class = c.rank_class
           and (e.dst_confidence > c.confidence
                or (e.dst_confidence = c.confidence and e.dst_overture_id < c.overture_id)))
    qualify row_number() over (
        partition by e.src
        order by e.dst_rank_class, e.dst_confidence desc, e.distance_m nulls last, e.dst_poi
    ) = 1
),

hop2 as (
    select b.src, b.src_poi, coalesce(n.dst_poi, b.dst_poi) as dst_poi, b.rule, b.distance_m
    from best as b
    left join best as n on n.src_poi = b.dst_poi
),

hop3 as (
    select b.src, b.src_poi, coalesce(n.dst_poi, b.dst_poi) as dst_poi, b.rule, b.distance_m
    from hop2 as b
    left join best as n on n.src_poi = b.dst_poi
)

select
    src as overture_id,
    src_poi as poi_id,
    dst_poi as duplicate_of,
    rule as duplicate_rule,
    round(distance_m, 1) as duplicate_distance_m
from hop3
