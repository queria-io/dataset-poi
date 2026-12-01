{# place と place_unverified の行。int_place_all の行に細分類（int_place_industry_detail）を足し、
   int_place_all と同じヒルベルト曲線の順に並べる。condition は int_place_all の列（a.*）への条件 #}
{% macro place_rows(condition) -%}
select
    a.* exclude (geometry),
    d.industry_detail_code,
    n.industry_detail_name,
    d.industry_detail_source,
    a.geometry
from {{ ref('int_place_all') }} as a
left join {{ ref('int_place_industry_detail') }} as d using (poi_id)
left join read_csv('reference/places/industry_detail.csv', header = true, all_varchar = true) as n
    using (industry_detail_code)
where {{ condition }}
order by st_hilbert(
    coalesce(a.longitude, 0), coalesce(a.latitude, 0),
    {'min_x': 122.0, 'min_y': 20.0, 'max_x': 154.0, 'max_y': 46.0}::box_2d
)
{%- endmacro %}
