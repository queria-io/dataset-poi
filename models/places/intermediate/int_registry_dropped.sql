{# 前の版の台帳にあって、今の台帳に無い飲食店営業の許可。1 行が許可 1 件。
   台帳の過去の版は Queria にも配布元にも残らないので、scripts/snapshot_history.py がビルドのたびに
   reference/history/registry_<日付>.parquet に許可を控え、今日より前で一番新しい控えと比べる。
   控えが今日の分しか無いうちは 0 行になる。許可は台帳の取得元・区市町村・名称・住所・業種・許可番号で見分ける。 #}

with snapshot as (
    select * from read_parquet('reference/history/registry_*.parquet')
),

previous as (
    select * from snapshot
    where snapshot_date = (select max(snapshot_date) from snapshot where snapshot_date < current_date)
)

select p.*
from previous as p
anti join {{ ref('int_registry_permit') }} as c
    on c.registry_source = p.registry_source
    and c.city_code = p.city_code
    and c.name = p.name
    and coalesce(c.address, '') = coalesce(p.address, '')
    and coalesce(c.business_type, '') = coalesce(p.business_type, '')
    and coalesce(c.license_no, '') = coalesce(p.license_no, '')
