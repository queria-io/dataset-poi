{# 飲食店（76・77）が今も営業している見込み（0〜1）。店の数を見込みの合計で数えるために使う。
   やめた店は届け出ずに台帳に残ることがあり、1 店ずつは見分けられないので、根拠の種類ごとの割合で表す。
   - 閉店（closed）は 0。公式の店舗一覧・公的な施設一覧に載る店は 1
   - 台帳の店: 許可の期限まで残った許可のうち、期限の時に店が続いていた割合（food_permit_renewal_rate）を、許可からの年数で
     割り当てる。やめる割合が毎年同じとみて、rate の（年数 / 期限までの年数）乗にする。許可日が無ければ有効期限から
     年数を求め、どちらも無ければ期間の半分とする
   - 地図データだけの店: 台帳のある区市町村で、地図の飲食店が台帳の店と対応する割合（map_food_match_rate）
   - 台帳のある区市町村で台帳に無い地図の店（registry_unlisted）は NULL。飲食店でない店も NULL
   割合の測り方は docs/quality.md。place_rows の a（int_place_all）の列を読む #}
{% macro operating_probability() -%}
{%- set term = var("food_permit_term_years") -%}
case
    when a.industry_code is null or a.industry_code not in ('76', '77') then null
    when a.status = 'closed' then 0
    when list_has_any(a.evidence, ['official_store_list', 'public_facility_list']) then 1
    when a.publish_basis = 'map_data' then
        case when not coalesce(contains(a.city_registry_kinds, 'food'), false) then {{ var("map_food_match_rate") }} end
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
