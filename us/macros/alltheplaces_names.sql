{# AllThePlaces の店を、ブランド名の行と店名の行に分ける。店ごとに別の名前を使うチェーンがあり、どちらかで一覧と合えばよい #}
{% macro alltheplaces_names() -%}
    (
        select * from {{ ref('int_alltheplaces') }}
        union
        select * replace ({{ name_key('name') }} as name_key, {{ name_core('name') }} as name_core) from {{ ref('int_alltheplaces') }}
    )
{%- endmacro %}
