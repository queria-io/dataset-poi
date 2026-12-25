{# 店でない場所。1 行が 1 か所。places.places に載せない場所のうち、地図で探す対象になるものを載せる。
   - overture: Overture の行のうち、人のいない設備（ATM・駐車場など、int_overture_store の unattended）と、
     分類から産業分類が決まらないもの（公園・寺社・史跡・山・川など、no_industry）。台帳・一覧の店と対応の付いた行、
     Overture のデータセットが重複・確からしさが低いとした行、閉店の手がかりのある行は除く。
     人のいない設備は unattended_kind に種類を持つ（atm / parking / locker / kiosk（自動販売機・貸し出しの機械）/
     photo_booth / other）。地図で既定では出さないなど、使う側が選べるようにする
   - bus / lake / evacuation: 国土数値情報のバス停留所・湖沼と、国土地理院の指定緊急避難場所
   - wikidata: Wikidata の項目のうち、店・ほかの行と対応が付かず、日本語版ウィキペディアに記事があり、廃止・閉鎖の日が無く、
     行政区画・駅・学校などでない項目（国技館など、地図データで位置がずれて店でない場所に入らなかったもの）
   - aed: 自治体の「AED設置箇所一覧」の AED（unattended_kind は aed）。名称は設置先の施設の名前。名前が同じ形（name_key）で
     300m 以内の店・施設（places.places）のうち最も近い 1 つを、設置先として located_in_poi_id に持つ
   Wikidata の項目と対応の付いた行は wikidata_id に QID を持つ（int_wikidata_match） #}

with matched as (
    select target_key as landmark_key, wikidata_id
    from {{ ref('int_wikidata_match') }}
    where target = 'landmark'
),

located as (
    select a.landmark_key, p.poi_id as located_in_poi_id
    from {{ ref('int_landmark_candidate') }} as a
    join {{ ref('places') }} as p
        on {{ name_key('p.name') }} = {{ name_key('a.name') }}
        and abs(p.latitude - a.latitude) < 0.003 and abs(p.longitude - a.longitude) < 0.004
    where a.source = 'aed'
      and {{ distance_m('a.latitude', 'a.longitude', 'p.latitude', 'p.longitude') }} <= 300
    qualify row_number() over (
        partition by a.landmark_key
        order by {{ distance_m('a.latitude', 'a.longitude', 'p.latitude', 'p.longitude') }}, p.poi_id
    ) = 1
),

wikidata as (
    select
        'wikidata' as source,
        w.wikidata_id as source_id,
        w.name,
        null as address,
        w.city_code,
        w.lat as latitude,
        w.lon as longitude,
        null as basic_category,
        null as unattended_kind,
        null as overture_confidence,
        'CC0-1.0' as license_ids,
        w.wikidata_id
    from {{ ref('stg_wikidata') }} as w
    where w.has_jawiki and not w.is_closed and w.is_landmark_kind
      and w.wikidata_id not in (select wikidata_id from {{ ref('int_wikidata_match') }})
)

select
    * rename (address as full_address),
    {{ local_government_code('city_code') }} as local_government_code,
    st_point(longitude, latitude) as geometry
from (
    select c.* exclude (landmark_key), m.wikidata_id, l.located_in_poi_id
    from {{ ref('int_landmark_candidate') }} as c
    left join matched as m using (landmark_key)
    left join located as l using (landmark_key)
    union all by name
    select * from wikidata
)
order by st_hilbert(longitude, latitude, {'min_x': 122.0, 'min_y': 20.0, 'max_x': 154.0, 'max_y': 46.0}::box_2d)
