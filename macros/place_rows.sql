{# place と place_unverified の行。int_place_all の行に細分類（int_place_industry_detail）を足し、
   int_place_all と同じヒルベルト曲線の順に並べる。condition は int_place_all の列（a.*）への条件 #}
{% macro place_rows(condition) -%}
select
    a.* exclude (geometry),
    d.industry_detail_code,
    n.industry_detail_name,
    d.industry_detail_source,
    a.publish_basis = 'map_data'
        and a.industry_code in ('76', '77')
        and coalesce(contains(a.city_registry_kinds, 'food'), false) as registry_unlisted,
    len(f.existence_sources) as existence_source_count,
    f.existence_sources,
    f.foursquare_place_id,
    f.foursquare_match_rule,
    f.foursquare_refreshed_on,
    f.foursquare_closed_on,
    f.foursquare_flags,
    w.wikidata_id,
    a.geometry
from {{ ref('int_place_all') }} as a
left join {{ ref('int_place_industry_detail') }} as d using (poi_id)
left join read_csv('reference/places/industry_detail.csv', header = true, all_varchar = true) as n
    using (industry_detail_code)
left join {{ ref('int_place_foursquare') }} as f using (poi_id)
left join {{ ref('int_wikidata_match') }} as w on w.target = 'place' and w.target_key = a.poi_id
where {{ condition }}
order by st_hilbert(
    coalesce(a.longitude, 0), coalesce(a.latitude, 0),
    {'min_x': 122.0, 'min_y': 20.0, 'max_x': 154.0, 'max_y': 46.0}::box_2d
)
{%- endmacro %}
