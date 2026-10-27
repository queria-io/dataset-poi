{# AllThePlaces の店と Overture の行の対応。1 行が Overture の行 1 つ。
   人のいない設備を除いた AllThePlaces の店のうち、150m 以内にあり、ブランド名（またはブランド名と支店名）が
   Overture の名称と同じ店のものとみなせるか、Overture の名称に含まれるもの。Overture の行ごとに一番近い店を採る。 #}

with atp as (
    select
        *,
        floor(lat / 0.002)::int as cell_y,
        floor(lon / 0.0025)::int as cell_x
    from {{ ref('raw_alltheplaces') }}
    where not coalesce(is_unattended, false) and name_norm is not null
),

atp_cell as (
    select a.place_id, a.cell_y + dy as cell_y, a.cell_x + dx as cell_x
    from atp as a, range(-1, 2) as y(dy), range(-1, 2) as x(dx)
),

pair as (
    select
        a.place_id,
        a.brand,
        a.spider,
        o.id as overture_id,
        {{ distance_m('a.lat', 'a.lon', 'o.latitude', 'o.longitude') }} as distance_m,
        {{ name_same('a.', 'o.') }} or {{ name_same('a.', 'o.alt_') }}
            or {{ name_same('a.branch_', 'o.') }} or {{ name_same('a.branch_', 'o.alt_') }}
            or (length(a.name_norm) >= 2
                and (contains(o.name_norm, a.name_norm) or contains(o.alt_name_norm, a.name_norm))) as name_same
    from atp_cell as c
    join atp as a using (place_id)
    join {{ ref('int_overture_place') }} as o on o.cell_y = c.cell_y and o.cell_x = c.cell_x
)

select p.overture_id, p.place_id as alltheplaces_id, p.brand as alltheplaces_brand, p.spider, p.distance_m
from pair as p
where p.name_same and p.distance_m <= 150
qualify row_number() over (partition by p.overture_id order by p.distance_m, p.place_id) = 1
