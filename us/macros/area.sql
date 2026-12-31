{# 地図データから読む範囲。ニューヨーク市・ロサンゼルス郡・サンフランシスコ市を囲む四角 #}
{% macro in_area(latitude, longitude) -%}
    (
        ({{ latitude }} between 40.49 and 40.92 and {{ longitude }} between -74.27 and -73.68)
        or ({{ latitude }} between 32.75 and 34.83 and {{ longitude }} between -118.95 and -117.64)
        or {{ in_san_francisco(latitude, longitude) }}
    )
{%- endmacro %}

{% macro in_san_francisco(latitude, longitude) -%}
    ({{ latitude }} between 37.70 and 37.84 and {{ longitude }} between -122.53 and -122.35)
{%- endmacro %}

{# サンフランシスコ市の事業者の登録の 1 件を返す URL。所有者の名前は含めない #}
{% macro sf_business_url(id) -%}
    'https://data.sf.gov/resource/g8m3-pdis.json?$select=uniqueid,dba_name,full_business_address,business_zip,self_reported_naics_code,lic_code_descriptions_list&uniqueid=' || {{ id }}
{%- endmacro %}
