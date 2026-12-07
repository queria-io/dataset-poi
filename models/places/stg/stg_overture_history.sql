{# Overture Maps の過去のリリースの点に、区域から都道府県を付けたもの。名称の正規化は int_overture_history が足す #}

select h.*, a.pref_code
from {{ ref('raw_overture_history') }} as h
join {{ poi_area() }} as a on st_contains(a.geometry, st_point(h.longitude, h.latitude))
