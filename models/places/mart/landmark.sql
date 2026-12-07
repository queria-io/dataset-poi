{# 店でない場所。1 行が 1 か所。places.place に載せない場所のうち、地図で探す対象になるものを載せる。
   - overture: Overture の行のうち、人のいない設備（ATM・駐車場など、int_overture_store の unattended）と、
     分類から産業分類が決まらないもの（公園・寺社・史跡・山・川など、no_industry）。台帳・一覧の店と対応の付いた行、
     Overture のデータセットが重複・確からしさが低いとした行、閉店の手がかりのある行は除く。
     人のいない設備のうち、自動販売機（分類 rental_kiosk。「サントリー」「ダイドードリンコ」）と証明写真機
     （photo_booth_rental）は、地図で探す対象にならず数が多いので載せない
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
        o.confidence as overture_confidence,
        o.source_licenses as license_ids
    from {{ ref('int_overture_store') }} as s
    join {{ ref('stg_overture') }} as o on o.id = s.overture_id
    where s.pre_exclude_reason in ('unattended', 'no_industry')
      and s.overture_exclude_reason is null
      and not s.has_closed_signal
      and coalesce(o.name_ja, o.name, '') <> ''
      and coalesce(o.taxonomy_primary, '') not in ('rental_kiosk', 'photo_booth_rental')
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
