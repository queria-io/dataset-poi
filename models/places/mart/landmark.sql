{# 店でない場所。1 行が 1 か所。places.place に載せない場所のうち、地図で探す対象になるものを載せる。
   - overture: Overture の行のうち、人のいない設備（ATM・駐車場など、int_overture_store の unattended）と、
     分類から産業分類が決まらないもの（公園・寺社・史跡・山・川など、no_industry）。台帳・一覧の店と対応の付いた行、
     Overture のデータセットが重複・確からしさが低いとした行、閉店の手がかりのある行は除く。
     人のいない設備は unattended_kind に種類を持つ（atm / parking / locker / kiosk（自動販売機・貸し出しの機械）/
     photo_booth / other）。地図で既定では出さないなど、使う側が選べるようにする
   - bus / lake / evacuation: 国土数値情報のバス停留所・湖沼と、国土地理院の指定緊急避難場所 #}

with overture as (
    select
        'overture' as source,
        o.id as source_id,
        coalesce(o.name_ja, o.name) as name,
        o.address,
        o.city_code,
        o.latitude,
        o.longitude,
        o.basic_category,
        case
            when s.pre_exclude_reason <> 'unattended' then null
            when o.taxonomy_primary = 'atm' or o.basic_category = 'atm' then 'atm'
            when o.basic_category = 'parking' then 'parking'
            when o.taxonomy_primary = 'package_locker' then 'locker'
            when o.taxonomy_primary = 'rental_kiosk' then 'kiosk'
            when o.taxonomy_primary = 'photo_booth_rental' or coalesce(o.name, '') like '%証明写真%' then 'photo_booth'
            else 'other'
        end as unattended_kind,
        o.confidence as overture_confidence,
        o.source_licenses as license_ids
    from {{ ref('int_overture_store') }} as s
    join {{ ref('stg_overture') }} as o on o.id = s.overture_id
    where s.pre_exclude_reason in ('unattended', 'no_industry')
      and s.overture_exclude_reason is null
      and not s.has_closed_signal
      and coalesce(o.name_ja, o.name, '') <> ''
      and s.overture_id not in (select overture_id from {{ ref('int_registry_overture') }})
),

listed as (
    select
        source,
        source_id,
        name,
        address,
        city_code,
        lat as latitude,
        lon as longitude,
        null as basic_category,
        null as unattended_kind,
        null as overture_confidence,
        license_id as license_ids
    from {{ ref('stg_landmark_list') }}
    where coalesce(name, '') <> ''
)

select
    *,
    {{ local_government_code('city_code') }} as local_government_code,
    st_point(longitude, latitude) as geometry
from (
    select * from overture
    union all by name
    select * from listed
)
order by st_hilbert(longitude, latitude, {'min_x': 122.0, 'min_y': 20.0, 'max_x': 154.0, 'max_y': 46.0}::box_2d)
