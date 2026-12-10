{# 店でない場所の公的な一覧（バス停・湖沼・指定緊急避難場所）。位置で範囲の区市町村を決める。湖沼は面の中の 1 点 #}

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
