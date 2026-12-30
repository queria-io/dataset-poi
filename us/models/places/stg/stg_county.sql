{# ニューヨーク市の 5 つの郡（区）の範囲 #}

select area_code as county_code, area_name as county_name, geometry
from us_census.geography.areas
where area_level = 'county' and state_code = '36' and area_code in ('36005', '36047', '36061', '36081', '36085')
