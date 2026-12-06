{# AllThePlaces の店と Overture の行の対応。1 行が Overture の行 1 つ。
   人のいない設備を除いた AllThePlaces の店のうち、次のどちらかに当たるもの。Overture の行ごとに一番近い店を採る。
   - 150m 以内にあり、ブランド名（またはブランド名と支店名）が Overture の名称と同じ店のものとみなせるか、
     Overture の名称に含まれる
   - 250m 以内にあり、支店名まで含めた名称（4 文字以上）が Overture の名称と同じ店のものとみなせるか、含まれる。
     公式の店舗一覧の位置は地図の中心などで店から 200m ほどずれることがあり（ITTO 個別指導学院）、支店名まで
     一致すれば別の店と取り違えにくいので、距離を広げる
   支店名で当てるのは、Overture の名称にブランド名も入っているときだけ。支店名は入っている建物の名前のことが多く
   （「ファミリーマート 那覇市立病院店」「ユニクロ イーアス沖縄豊崎店」）、ブランド名が無いと建物そのものや
   同じ建物の別の店に当たる #}

{#- Overture の名称に AllThePlaces のブランド名（屋号）が入っている #}
{%- set brand_in_overture -%}
    coalesce(length(a.name_core) >= 2
        and (contains(o.name_norm, a.name_core) or contains(o.alt_name_norm, a.name_core)), false)
{%- endset %}

with atp as (
    select
        *,
        floor(lat / 0.002)::int as cell_y,
        floor(lon / 0.0025)::int as cell_x
    from {{ ref('stg_alltheplaces') }}
    where not coalesce(is_unattended, false) and name_norm is not null
),

atp_cell as (
    select a.place_id, a.cell_y + dy as cell_y, a.cell_x + dx as cell_x
    -- 250m まで拾うので、隣の 2 つ先のセルまで見る（1 セルは約 220m）
    from atp as a, range(-2, 3) as y(dy), range(-2, 3) as x(dx)
),

pair as (
    select
        a.place_id,
        a.brand,
        a.spider,
        o.id as overture_id,
        {{ distance_m('a.lat', 'a.lon', 'o.latitude', 'o.longitude') }} as distance_m,
        {{ name_same('a.', 'o.') }} or {{ name_same('a.', 'o.alt_') }}
            or ({{ brand_in_overture }} and ({{ name_same('a.branch_', 'o.') }} or {{ name_same('a.branch_', 'o.alt_') }}))
            or (length(a.name_norm) >= 2
                and (contains(o.name_norm, a.name_norm) or contains(o.alt_name_norm, a.name_norm))) as name_same,
        a.branch is not null and {{ brand_in_overture }} and (
            {{ name_same('a.branch_', 'o.') }} or {{ name_same('a.branch_', 'o.alt_') }}
            or (length(a.branch_name_core) >= 4
                and (contains(o.name_norm, a.branch_name_core) or contains(o.alt_name_norm, a.branch_name_core)))
        ) as branch_same
    from atp_cell as c
    join atp as a using (place_id)
    join {{ ref('int_overture_place') }} as o on o.cell_y = c.cell_y and o.cell_x = c.cell_x
)

select p.overture_id, p.place_id as alltheplaces_id, p.brand as alltheplaces_brand, p.spider, p.distance_m
from pair as p
where (p.name_same and p.distance_m <= 150) or (p.branch_same and p.distance_m <= 250)
qualify row_number() over (partition by p.overture_id order by p.distance_m, p.place_id) = 1
