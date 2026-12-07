{# 範囲の都道府県と区域。範囲は環境変数 POI_PREFECTURES（カンマ区切りの都道府県コード、既定の all は全国）で決める #}

{% macro poi_prefectures() %}
    {%- set value = env_var('POI_PREFECTURES', 'all') | trim -%}
    {%- if value == 'all' -%}
        {%- set codes = [] -%}
        {%- for i in range(1, 48) %}{% do codes.append('%02d' % i) %}{% endfor -%}
    {%- else -%}
        {%- set codes = [] -%}
        {%- for c in value.split(',') if c | trim %}{% do codes.append('%02d' % (c | trim | int)) %}{% endfor -%}
    {%- endif -%}
    {{ return(codes) }}
{% endmacro %}

{# 範囲の都道府県コードを SQL の並び（'13', '21'）にしたもの #}
{% macro poi_codes() %}
    {{- return("'" ~ poi_prefectures() | join("', '") ~ "'") -}}
{% endmacro %}

{# 範囲の都道府県の区市町村の区域（東京都は島しょを含む）。政令指定都市は区の区域と重なるので、市の区域を除いて区の区域を使う #}
{% macro poi_area() %}
(
    select prefecture_code as pref_code, left(local_government_code, 5) as city_code, geometry
    from overturemaps.divisions.division_area
    where prefecture_code in ({{ poi_codes() }}) and is_municipality and is_land
      and left(local_government_code, 5) not in (
          select m.lg_code_5
          from lg_code.main.mart_lg_code as m
          join lg_code.main.mart_lg_code as w
              on w.pref_code = m.pref_code and w.code_type = 'ward' and starts_with(w.city, m.city)
          where m.pref_code in ({{ poi_codes() }}) and m.code_type = 'municipality'
      )
)
{% endmacro %}

{# 範囲の都道府県の区市町村（政令指定都市の区を含む） #}
{% macro poi_municipality() %}
(
    select lg_code_5 as city_code, city as city_name, pref_code
    from lg_code.main.mart_lg_code
    where pref_code in ({{ poi_codes() }}) and code_type in ('municipality', 'ward')
)
{% endmacro %}

{# 範囲の都道府県のコードと名前 #}
{% macro poi_prefecture() %}
(
    select pref_code, prefecture
    from lg_code.main.mart_lg_code
    where pref_code in ({{ poi_codes() }}) and code_type = 'prefecture'
)
{% endmacro %}

{# 都道府県コードごとの区域の外接矩形 {pref: [xmin, ymin, xmax, ymax]}。行グループの統計で読み飛ばす条件に使う。
   mainland のときは、東京都を本土と隣県の縁の矩形にする（島しょまで含めると外接矩形が広がりすぎる）。
   margin は四方に広げる度数 #}
{% macro poi_bboxes(margin=0, mainland=false) %}
    {%- if not execute -%}{{ return({}) }}{%- endif -%}
    {%- set rows = run_query(
        "select pref_code, min(st_xmin(geometry)), min(st_ymin(geometry)), max(st_xmax(geometry)), max(st_ymax(geometry))"
        ~ " from " ~ poi_area() ~ " group by pref_code"
    ) -%}
    {%- set boxes = {} -%}
    {%- for r in rows -%}
        {%- if mainland and r[0] == '13' -%}
            {%- do boxes.update({r[0]: [138.9, 35.45, 140.0, 35.95]}) -%}
        {%- else -%}
            {%- do boxes.update({r[0]: [r[1] | float - margin, r[2] | float - margin, r[3] | float + margin, r[4] | float + margin]}) -%}
        {%- endif -%}
    {%- endfor -%}
    {{ return(boxes) }}
{% endmacro %}

{# 外接矩形のどれかに入る条件。boxes は poi_bboxes() の値 #}
{% macro in_bboxes(boxes, x, y) %}
    {%- if not boxes -%}false{%- else -%}
    ({% for b in boxes.values() %}{{ ' or ' if not loop.first }}({{ x }} between {{ b[0] }} and {{ b[2] }} and {{ y }} between {{ b[1] }} and {{ b[3] }}){% endfor %})
    {%- endif -%}
{% endmacro %}

{# int_name_lookup の正規化した名称の列。prefix を付けて読むと、同じ行の別の名称（Overture の name と name_ja）を並べられる #}
{% macro name_lookup_columns(alias, prefix='') %}
    {%- for c in ['name_norm', 'name_core', 'has_brand', 'name_bigrams', 'romaji_core'] -%}
        {{ ', ' if not loop.first }}{{ alias }}.{{ c }} as {{ prefix }}{{ c }}
    {%- endfor -%}
{% endmacro %}
