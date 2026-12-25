{# 店でない場所の公的な一覧（バス停・湖沼・指定緊急避難場所・AED）。位置で範囲の区市町村を決める。湖沼は面の中の 1 点。
   AED は自治体の「AED設置箇所一覧」の行のうち、座標があり、外部の人が使える行。個人の家に置かれた AED（名称に「個人」とある行）は載せない。source_id は municipal_aed の national_key #}

select 'bus' as source, null as source_id, b.stop_name as name, null as address, area.city_code,
    st_y(b.geometry) as lat, st_x(b.geometry) as lon, 'CC-BY-4.0' as license_id
from nlftp.transit.bus_stops as b
join {{ poi_area() }} as area on st_contains(area.geometry, b.geometry)
where b.prefecture_code in ({{ poi_codes() }})
union all
select 'lake', null, l.lake_name, null, area.city_code,
    st_y(st_pointonsurface(l.geometry)), st_x(st_pointonsurface(l.geometry)), 'CC-BY-4.0'
from nlftp.water.lakes as l
join {{ poi_area() }} as area on st_contains(area.geometry, st_pointonsurface(l.geometry))
union all
select 'evacuation', e.site_id, e.site_name, null, area.city_code, st_y(e.geometry), st_x(e.geometry), 'JP-GSI-PDL-1.0'
from gsi.disaster.emergency_evacuation_sites as e
join {{ poi_area() }} as area on st_contains(area.geometry, e.geometry)
union all
select 'aed', a.national_key, a.name, a.address, area.city_code, a.lat, a.lon, 'CC-BY-4.0'
from (
    select national_key, "名称" as name, nullif("所在地_連結表記", '') as address,
        try_cast("緯度" as double) as lat, try_cast("経度" as double) as lon
    from municipal_aed.ods.aed
    where "外部利用不可" <> '外部利用不可' and "名称" not like '%個人%'
) as a
join {{ poi_area() }} as area on st_contains(area.geometry, st_point(a.lon, a.lat))
where a.lat between 20 and 46 and a.lon between 122 and 154
