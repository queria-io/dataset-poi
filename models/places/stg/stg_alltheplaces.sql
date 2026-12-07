{# alltheplaces.places.place と data/alltheplaces_extra/ のスパイダーの出力のうち、位置が範囲の都道府県の区市町村に入る行。
   東京都の島しょは範囲の外。名称・電話番号の正規化は int_alltheplaces が足す #}

with place as (
    select place_id, spider, brand, brand_wikidata, name, branch, category_key, category, is_unattended, address, phone,
        website, opening_hours, lat, lon, run_date
    from alltheplaces.places.place
    where {{ in_bboxes(poi_bboxes(mainland=true), 'lon', 'lat') }}
    union all by name
    select * from {{ ref('raw_alltheplaces_extra') }}
)
select a.*, area.pref_code, area.city_code
from place as a
join {{ poi_area() }} as area on st_contains(area.geometry, st_point(a.lon, a.lat))
