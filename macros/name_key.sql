{# Wikidata の名前と店・場所の名前を比べるための形。小文字にし、空白・中黒・括弧・ハイフンを外す #}
{% macro name_key(column) -%}
    nullif(regexp_replace(lower({{ column }}), '[\s　・･()（）「」『』\-－‐ー―]', '', 'g'), '')
{%- endmacro %}
