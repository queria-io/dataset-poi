{# 法人番号の形（13 桁の数字で、先頭の検査用数字が合う）かどうか #}
{% macro is_legal_entity_number(column) -%}
    coalesce(regexp_full_match({{ column }}, '[0-9]{13}')
        and 9 - list_sum(list_transform(
            range(1, 13),
            lambda i: try_cast(substr({{ column }}, 14 - i, 1) as integer) * (case when i % 2 = 1 then 1 else 2 end)
        )) % 9 = try_cast(substr({{ column }}, 1, 1) as integer), false)
{%- endmacro %}
