{# 台帳の店と Overture の行の対応。1 行が台帳の店 1 つで、対応の付いた店だけを持つ。

   同じ店とみなす組（match_rule）:
   1. phone: 電話番号が同じで 200m 以内（台帳に座標が無ければ同じ区市町村）。百貨店・駅ビルの代表番号のように
      3 つ以上の点と店が持つ番号は、名称も比べて合うときに限る
   2. name: 名称が同じ店のものとみなせて（name_same）、次のどれか
      - 町名と番地まで住所が同じ
      - 番地の数字が同じで 600m 以内（Overture の住所がローマ字のとき）
      - 200m 以内。ただし台帳の座標が町字の代表点まで（粗い）なら、屋号が同じで 800m 以内
   3. romaji: 2 と同じ。名称をローマ字にして比べる（romaji_same）
   2・3 は次の組を除く
   - Overture の行がモール・駅・病院などの建物で、屋号が同じでない（テナントの許可が建物の点に当たる）
   - 住所が食い違い、屋号の一致ではなく片方が他方を含むだけで、その共通の部分（ブランド名）を持つ別の
     Overture の点が 300m 以内にある（駅の両側・駅ビルの中の同じチェーンの別の店）
   - Overture の名前が台帳の名前の途中に出てきて（「てんや 昭島モリタウン店」と「モリタウン昭島」）、
     同じ区市町村の台帳の住所に建物名として出てくる（建物の点にテナントが当たる）

   振り分け:
   - 有効な許可のある店を先に当てる。店ごとに一番よい組を選び（電話番号・住所・屋号が同じ組を先、次に近い順）、
     1 つの Overture の行を複数の店が選んだら、一番よい組の店がその行を取る（role = matched）
   - 取れなかった店のうち、屋号が取った店と同じか、名前が Overture の名前で始まる店（スーパーの売り場ごとの許可）は、
     取った店と同じ店にまとめる（role = merged、merged_into に取った店）
   - それ以外の取れなかった店は、まだ誰も取っていない行から選び直す。選び直しでも取り合いになったら同じ決め方をし、
     選び直す店が無くなるまでくり返す
   - 最後に、有効な許可の無い店（期限切れ）を、残った行に同じやり方で当てる（role = expired） #}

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

same_brand_near as (
    select c.establishment_id, c.overture_id
    from contained as c
    join ov as o
        on o.id <> c.overture_id
        and abs(o.latitude - c.overture_latitude) < 0.003
        and abs(o.longitude - c.overture_longitude) < 0.004
        and (starts_with(o.name_core, c.brand) or starts_with(o.alt_name_core, c.brand))
    where {{ distance_m('c.overture_latitude', 'c.overture_longitude', 'o.latitude', 'o.longitude') }} <= 300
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

judged as (
    select
        p.*,
        case
            when p.phone_equal
                and (p.distance_m <= 200 or (p.registry_has_no_location and p.overture_city_code = p.city_code))
                and (not p.phone_is_shared or p.name_same or p.romaji_same)
                and not (p.overture_is_host and not p.name_equal) then 'phone'
            when b.overture_id is not null or s.overture_id is not null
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
),

accepted as (
    select * from judged where match_rule is not null
),

{% set better = 'score desc, distance_m asc nulls last, establishment_id, overture_id' %}

{#- 取り合いの振り分けを rounds 回くり返す。各回、まだ決まっていない店が、まだ誰も取っていない行から一番よい組を選び、
    同じ行を選んだ店のうち一番よい組の店が取る。東京都の全件では 4 回目までに選び直す店が無くなる #}
{%- set rounds = 6 %}
{%- for k in range(1, rounds + 1) %}

valid_first_{{ k }} as (
    select a.*
    from accepted as a
    where a.is_valid
    {%- for j in range(1, k) %}
      and a.establishment_id not in (select establishment_id from valid_won_{{ j }})
      and a.establishment_id not in (select establishment_id from merged_{{ j }})
      and a.overture_id not in (select overture_id from valid_won_{{ j }})
    {%- endfor %}
    qualify row_number() over (partition by a.establishment_id order by {{ better }}) = 1
),

valid_won_{{ k }} as (
    select * from valid_first_{{ k }}
    qualify row_number() over (partition by overture_id order by {{ better }}) = 1
),

merged_{{ k }} as (
    select l.establishment_id, l.overture_id, w.establishment_id as merged_into, l.match_rule, l.distance_m
    from valid_first_{{ k }} as l
    join valid_won_{{ k }} as w using (overture_id)
    where l.establishment_id <> w.establishment_id
      and (l.registry_name_core = w.registry_name_core or starts_with(l.registry_name_norm, l.overture_name_core))
),
{%- endfor %}

valid_won as (
    {%- for k in range(1, rounds + 1) %}
    select * from valid_won_{{ k }}{% if not loop.last %} union all{% endif %}
    {%- endfor %}
),

merged as (
    {%- for k in range(1, rounds + 1) %}
    select * from merged_{{ k }}{% if not loop.last %} union all{% endif %}
    {%- endfor %}
),

expired_first as (
    select * from accepted
    where not is_valid and overture_id not in (select overture_id from valid_won)
    qualify row_number() over (partition by establishment_id order by {{ better }}) = 1
),

expired_won as (
    select * from expired_first
    qualify row_number() over (partition by overture_id order by {{ better }}) = 1
)

select establishment_id, overture_id, 'matched' as role, null as merged_into, match_rule, distance_m
from valid_won
union all
select establishment_id, overture_id, 'merged', merged_into, match_rule, distance_m
from merged
union all
select establishment_id, overture_id, 'expired', null, match_rule, distance_m
from expired_won
