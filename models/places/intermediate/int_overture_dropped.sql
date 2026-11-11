{# 前のリリースにあって最新のリリースから消えた Overture の点のうち、営業中とみなした台帳の店のどれかと
   同じ店に見えるもの。1 行が台帳の店と消えた点の組。
   - 前のリリースの点: data/sources/overture_history.parquet（配布元に残っているリリースだけ）
   - reference/history/place_<release>.csv: ビルドのたびに scripts/snapshot_history.py が控える、
     営業中の行と Overture の点の対応。来月以降、対応していた点が消えたことをここから拾う
   台帳の店と消えた点の組は、Overture と対応の付いていない店（registry_only）について、屋号が同じか名称が
   同じ店のものとみなせて（name_same）200m 以内のもの。 #}

with history as (
    select * from {{ ref('raw_overture_history') }}
    where id not in (select id from {{ ref('raw_overture') }})
),

reg as (
    select r.*
    from {{ ref('int_registry_establishment') }} as r
    where r.is_valid and r.lat is not null
      and r.establishment_id not in (select establishment_id from {{ ref('int_registry_match') }})
      and r.establishment_id not in (select establishment_id from {{ ref('int_ai_match') }})
),

reg_cell as (
    select r.establishment_id, floor(r.lat / 0.002)::int + dy as cell_y, floor(r.lon / 0.0025)::int + dx as cell_x
    from reg as r, range(-1, 2) as y(dy), range(-1, 2) as x(dx)
),

by_name as (
    select r.establishment_id, h.id as overture_id, h.release
    from reg_cell as c
    join reg as r using (establishment_id)
    join history as h
        on floor(h.latitude / 0.002)::int = c.cell_y and floor(h.longitude / 0.0025)::int = c.cell_x
    where {{ distance_m('r.lat', 'r.lon', 'h.latitude', 'h.longitude') }} <= 200
      and {{ name_same('r.', 'h.') }}
),

-- 前のビルドで営業中の行と対応していた点のうち、最新のリリースに無いもの
by_snapshot as (
    select s.poi_id, s.overture_id, s.overture_release as release
    from read_csv(
        'reference/history/place_*.csv',
        header = true,
        columns = {'poi_id': 'varchar', 'status': 'varchar', 'overture_id': 'varchar', 'overture_release': 'varchar'}
    ) as s
    where s.overture_id is not null
      and s.overture_id not in (select id from {{ ref('raw_overture') }})
)

select md5('registry:' || establishment_id) as poi_id, overture_id, release
from by_name
union
select poi_id, overture_id, release
from by_snapshot
