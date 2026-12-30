{# 地図データから読む範囲。ニューヨーク市とロサンゼルス郡を囲む四角 #}
{% macro in_area(latitude, longitude) -%}
    (
        ({{ latitude }} between 40.49 and 40.92 and {{ longitude }} between -74.27 and -73.68)
        or ({{ latitude }} between 32.75 and 34.83 and {{ longitude }} between -118.95 and -117.64)
    )
{%- endmacro %}
