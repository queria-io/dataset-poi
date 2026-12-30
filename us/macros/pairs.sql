{# a の店と b の店の組のうち、同じ店とみなすもの。match_rule は address（同じ住所で名前が似ている。座標が 1km 以上離れているものは除く）、
   phone（200m 以内の同じ電話番号で、住所か名前も合う）、nearby（近くにあり名前がほぼ同じ） #}
{% macro pairs(a, a_id, b, b_id, on='true', phone=true) -%}
    select a.{{ a_id }} as a_id, b.{{ b_id }} as b_id, 1 as rule_rank, 'address' as match_rule, {{ distance_m('a', 'b') }} as distance_m,
        jaro_winkler_similarity(a.name_key, b.name_key) as name_similarity
    from {{ a }} as a join {{ b }} as b on a.address_key = b.address_key and {{ on }}
    where {{ similar_names('a', 'b') }} and coalesce({{ distance_m('a', 'b') }}, 0) < 1000
    {% if phone %}
    union all
    select a.{{ a_id }}, b.{{ b_id }}, 2, 'phone', {{ distance_m('a', 'b') }}, jaro_winkler_similarity(a.name_key, b.name_key)
    from {{ a }} as a join {{ b }} as b on a.phone_key = b.phone_key and {{ on }}
    where {{ distance_m('a', 'b') }} < 200 and (a.address_key = b.address_key or {{ similar_names('a', 'b') }})
    {% endif %}
    union all
    select a.{{ a_id }}, b.{{ b_id }}, 3, 'nearby', {{ distance_m('a', 'b') }}, jaro_winkler_similarity(a.name_key, b.name_key)
    from (
        select *, {{ grid('latitude') }} + dy as gy, {{ grid('longitude') }} + dx as gx
        from {{ a }}, (values (-1), (0), (1)) as v(dy), (values (-1), (0), (1)) as h(dx)
    ) as a
    join {{ b }} as b on a.gy = {{ grid('b.latitude') }} and a.gx = {{ grid('b.longitude') }} and {{ on }}
    where {{ same_names_nearby('a', 'b') }}
{%- endmacro %}
