{# 名前が個人の氏名とみられるか。「姓,名」の形か、所有者の名前と同じで、すべての語が人の姓名に使われているもの。
   owners は所有者の名前の語の並びの一覧、person_words は「姓, 名」の形の所有者に出てくる語の一覧 #}
{% macro is_person(name) -%}
    (
        regexp_matches(upper({{ name }}), '^[A-Z''-]+,([A-Z]+( [A-Z]+)?| [A-Z]+ [A-Z])$')
        or (
            {{ name_core(name) }} = {{ name_key(name) }}
            and len(regexp_extract_all(upper({{ name }}), '[A-Z]{2,}')) between 2 and 4
            and list_contains(owners, list_sort(regexp_extract_all(upper({{ name }}), '[A-Z]{2,}')))
            and list_has_all(person_words, regexp_extract_all(upper({{ name }}), '[A-Z]{2,}'))
        )
    )
{%- endmacro %}
