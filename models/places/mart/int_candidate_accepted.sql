{# 台帳の店と Overture の行の組（int_candidate_pair）のうち、同じ店とみなす組。1 行が組 1 つ。
   match_rule の決め方は int_registry_match の説明にある。score は組のよさで、取り合いの振り分けと、
   取れなかった Overture の行を同じ店の重複としてまとめる（int_overture_duplicate）のに使う。 #}

with pair as (
    select * from {{ ref('int_candidate_pair') }}
),

ov as (
    select * from {{ ref('int_overture_place') }}
),

reg as (
    select * from {{ ref('int_registry_establishment') }}
),

-- 片方が他方を含むだけで当てる組のブランド名（短い方の屋号）
contained as (
    select
        p.establishment_id,
        p.overture_id,
        p.overture_latitude,
        p.overture_longitude,
        case when length(p.registry_name_core) <= length(p.overture_name_core)
            then p.registry_name_core else p.overture_name_core end as brand
    from pair as p
    where p.name_same and not p.name_equal and p.address_conflict
      and not p.address_equal and not p.address_numbers_equal
      and p.registry_name_core is not null and p.overture_name_core is not null
),

-- 約 330m 四方の格子 3×3 の中だけを結合する。範囲の条件だけの結合は全国の Overture の行と総当たりになる
same_brand_near as (
    select c.establishment_id, c.overture_id
    from (
        select c.*, floor(c.overture_latitude / 0.003)::int + dy as near_y, floor(c.overture_longitude / 0.004)::int + dx as near_x
        from contained as c, range(-1, 2) as y(dy), range(-1, 2) as x(dx)
    ) as c
    join (
        select id, name_core, alt_name_core, latitude, longitude,
            floor(latitude / 0.003)::int as near_y, floor(longitude / 0.004)::int as near_x
        from ov
    ) as o using (near_y, near_x)
    where o.id <> c.overture_id
      and abs(o.latitude - c.overture_latitude) < 0.003
      and abs(o.longitude - c.overture_longitude) < 0.004
      and (starts_with(o.name_core, c.brand) or starts_with(o.alt_name_core, c.brand))
      and {{ distance_m('c.overture_latitude', 'c.overture_longitude', 'o.latitude', 'o.longitude') }} <= 300
    group by all
),

-- Overture の名前が台帳の名前の途中に出てきて、同じ区市町村の台帳の住所に建物名として出てくる
building as (
    select p.establishment_id, p.overture_id
    from pair as p
    where not p.name_equal
      and length(p.overture_name_core) >= 3
      and contains(p.registry_name_core, p.overture_name_core)
      and not starts_with(p.registry_name_core, p.overture_name_core)
      and exists (
          select 1 from reg
          where reg.city_code = p.city_code and contains(reg.address_text, p.overture_name_core)
      )
),

-- AllThePlaces のチェーンの店と対応の付いた Overture の行で、台帳・一覧の名称にそのブランド名が無い組。
-- 病院・学校・駅ビルの中の店は支店名が建物の名前（「ファミリーマート 鹿児島市立病院店」）なので、名称の含み合いで
-- 建物（病院）の一覧の行に当たってしまう
other_brand as (
    select p.establishment_id, p.overture_id
    from pair as p
    join {{ ref('int_alltheplaces_match') }} as m using (overture_id)
    join {{ ref('stg_alltheplaces') }} as a on a.place_id = m.alltheplaces_id
    where not p.name_equal
      and length(a.name_core) >= 2
      and not contains(coalesce(p.registry_name_norm, ''), a.name_core)
),

judged as (
    select
        p.*,
        case
            when p.phone_equal
                and (p.distance_m <= 200 or (p.registry_has_no_location and p.overture_city_code = p.city_code))
                and (not p.phone_is_shared or p.name_same or p.romaji_same)
                and not (p.overture_is_host and not p.name_equal) then 'phone'
            when b.overture_id is not null or s.overture_id is not null or ob.overture_id is not null
                or (p.overture_is_host and not p.name_equal) then null
            when p.name_same and (
                p.address_equal
                or (p.address_numbers_equal and p.distance_m <= 600)
                or (not p.registry_location_is_coarse and p.distance_m <= 200)
                or (p.registry_location_is_coarse and p.name_equal and p.distance_m <= 800)
            ) then 'name'
            when p.romaji_same and (
                p.address_equal
                or (p.address_numbers_equal and p.distance_m <= 600)
                or (not p.registry_location_is_coarse and p.distance_m <= 200)
            ) then 'romaji'
        end as match_rule,
        p.phone_equal::int * 4 + p.address_equal::int * 2 + p.name_equal::int * 2
            + p.name_same::int + p.address_numbers_equal::int as score
    from pair as p
    left join same_brand_near as s using (establishment_id, overture_id)
    left join building as b using (establishment_id, overture_id)
    left join other_brand as ob using (establishment_id, overture_id)
)

select * from judged where match_rule is not null
