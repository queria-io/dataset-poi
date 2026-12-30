{# places と unverified_places の行。int_place_all の行に細分類（int_place_industry_detail）を足し、
   int_place_all と同じヒルベルト曲線の順に並べる。condition は int_place_all の列（a.*）への条件 #}
{% macro place_rows(condition) -%}
select
    a.* exclude (geometry) rename (
        address as full_address,
        name_romaji as name_romanized,
        operator_corporate_number as operator_legal_entity_number,
        opened_on as opened_date,
        opened_on_basis as opened_date_basis,
        registry_replaced as is_registry_replaced,
        registry_replaced_on as registry_replaced_date,
        permit_closed_on as permit_closed_date
    ),
    d.industry_detail_code,
    n.industry_detail_name,
    d.industry_detail_source,
    coalesce(
        a.publish_basis = 'map_data'
            and a.industry_code in ('76', '77')
            and contains(a.city_registry_kinds, 'food'),
        false
    ) as registry_unlisted,
    {{ operating_probability() }} as operating_probability,
    {{ count_weight() }} as count_weight,
    len(f.existence_sources) as existence_source_count,
    f.existence_sources,
    f.foursquare_place_id,
    f.foursquare_match_rule,
    f.foursquare_refreshed_on as foursquare_refreshed_date,
    f.foursquare_closed_on as foursquare_closed_date,
    f.foursquare_flags,
    w.wikidata_id,
    l.first_listed_on as first_listed_date,
    l.first_listed_source,
    coalesce(h.first_seen_at, b.built_at) as first_seen_at,
    a.geometry
from {{ ref('int_place_all') }} as a
left join {{ ref('int_place_industry_detail') }} as d using (poi_id)
left join {{ ref('stg_industry_detail') }} as n
    using (industry_detail_code)
left join {{ ref('int_place_foursquare') }} as f using (poi_id)
left join {{ ref('int_place_first_listed') }} as l using (poi_id)
left join {{ ref('int_wikidata_match') }} as w on w.target = 'place' and w.target_key = a.poi_id
left join (
    select poi_id, min(valid_from) as first_seen_at from {{ ref('stg_place_history') }} group by poi_id
) as h using (poi_id)
cross join {{ ref('int_build_time') }} as b
where {{ condition }}
order by st_hilbert(
    coalesce(a.longitude, 0), coalesce(a.latitude, 0),
    {'min_x': 122.0, 'min_y': 20.0, 'max_x': 154.0, 'max_y': 46.0}::box_2d
)
{%- endmacro %}
