{# sep で区切った文字列の重複を除き、並べ直してつなぎ直す #}
{% macro distinct_join(expr, sep) -%}
    nullif(array_to_string(list_sort(list_distinct(string_split({{ expr }}, '{{ sep }}'))), '{{ sep }}'), '')
{%- endmacro %}
