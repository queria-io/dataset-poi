{# 飲食店（76・77）が今も営業している見込み（0〜1）。店の数を見込みの合計で数えるために使う。
   やめた店は届け出ずに台帳に残ることがあり、1 店ずつは見分けられないので、根拠の種類ごとの割合で表す。
   - 閉店（closed）は 0。公式の店舗一覧・公的な施設一覧に載る店は 1
   - 台帳の店: 許可の期限まで残った許可のうち、期限の時に店が続いていた割合（food_permit_renewal_rate）を、許可からの年数で
     割り当てる。やめる割合が毎年同じとみて、rate の（年数 / 期限までの年数）乗にする。許可日が無ければ有効期限から
     年数を求め、どちらも無ければ期間の半分とする
   - 地図データだけの店: 地図の飲食店のうち営業しているものの割合を、どの区市町村でも map_food_match_rate とみる。
     その区市町村で台帳と対応した分（m）を除いた残りを、対応しなかった店に等しく割り当てて (rate - m) / (1 - m) にする。
     台帳が区市町村の店をほとんど載せていれば 0、一部しか載せていなければその分だけ大きくなる
   - 飲食店でない店は NULL
   割合の測り方は docs/quality.md。place_rows の a（int_place_all）の列を読む #}
{% macro operating_probability() -%}
{%- set term = var("food_permit_term_years") -%}
{#- 区市町村の地図の飲食店のうち、台帳の店と対応したものの割合。地図データだけの店がある区市町村では 1 にならない -#}
{%- set matched -%}
    avg(case when a.industry_code in ('76', '77') and a.overture_id is not null and a.status in ('confirmed', 'map_only')
        then (a.status = 'confirmed')::int end) over (partition by a.city_code)
{%- endset -%}
case
    when a.industry_code is null or a.industry_code not in ('76', '77') then null
    when a.status = 'closed' then 0
    when list_has_any(a.evidence, ['official_store_list', 'public_facility_list']) then 1
    when a.publish_basis = 'map_data' then
        greatest(0, ({{ var("map_food_match_rate") }} - {{ matched }}) / (1 - {{ matched }}))
    else power(
        {{ var("food_permit_renewal_rate") }},
        greatest(0, least({{ term }}, coalesce(
            date_diff('day', a.permit_date_latest, current_date) / 365.25,
            {{ term }} - date_diff('day', current_date, a.permit_expire_date) / 365.25,
            {{ term }} / 2
        ))) / {{ term }}
    )
end::double
{%- endmacro %}
