{# 地図データから読む範囲。ニューヨーク市・ロサンゼルス郡・サンフランシスコ市・シアトル市を囲む四角 #}
{% macro in_area(latitude, longitude) -%}
    (
        ({{ latitude }} between 40.49 and 40.92 and {{ longitude }} between -74.27 and -73.68)
        or ({{ latitude }} between 32.75 and 34.83 and {{ longitude }} between -118.95 and -117.64)
        or {{ in_san_francisco(latitude, longitude) }}
        or ({{ latitude }} between 47.49 and 47.74 and {{ longitude }} between -122.44 and -122.21)
    )
{%- endmacro %}

{% macro in_san_francisco(latitude, longitude) -%}
    ({{ latitude }} between 37.70 and 37.84 and {{ longitude }} between -122.53 and -122.35)
{%- endmacro %}

{# サンフランシスコ市の事業者の登録の 1 件を返す URL。所有者の名前は含めない #}
{% macro sf_business_url(id) -%}
    'https://data.sf.gov/resource/g8m3-pdis.json?$select=uniqueid,dba_name,full_business_address,business_zip,self_reported_naics_code,lic_code_descriptions_list&uniqueid=' || {{ id }}
{%- endmacro %}

{# シアトル市の事業免許の 1 件を返す URL。事業者の名前は含めない #}
{% macro seattle_business_url(id) -%}
    'https://data.seattle.gov/resource/wnbq-64tb.json?$select=city_account_number,trade_name,naics_code,naics_description,street_address,zip&city_account_number=' || {{ id }}
{%- endmacro %}

{# 飲食店と食料品店のほかの業種も載せる地域。全業種の事業者の一覧がある市 #}
{% macro has_other_trades(county_code) -%}
    {{ county_code }} in ('06075', '53033')
{%- endmacro %}
