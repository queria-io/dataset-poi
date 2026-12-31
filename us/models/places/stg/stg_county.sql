{# ニューヨーク市の 5 つの郡（区）、ロサンゼルス郡、サンフランシスコ市（郡と同じ範囲）、シアトル市。
   シアトル市は、キング郡のコードと名前に市の境界を付ける #}

select c.area_code as county_code, c.area_name as county_name, coalesce(p.geometry, c.geometry) as geometry
from us_census.geography.areas as c
left join us_census.geography.areas as p on p.area_level = 'place' and p.area_code = '5363000' and c.area_code = '53033'
where c.area_level = 'county' and c.area_code in ('36005', '36047', '36061', '36081', '36085', '06037', '06075', '53033')
