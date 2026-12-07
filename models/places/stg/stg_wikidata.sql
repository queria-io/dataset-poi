{# Wikidata の項目に、名前を比べる形（name_keys）と、landmark に足してよい種類か（is_landmark_kind）を足す。
   行政区画・町や字・駅・学校・病院・道路・企業・店・住まいなどは、ほかの一覧や住所の検索が持つので足さない（既存の行への QID には使う）。
   種類（P31）の名前が無い項目は何の場所か分からないので足さない #}

select
    *,
    list_distinct(list_filter(
        list_transform(list_prepend(name, aliases), x -> {{ name_key('x') }}),
        x -> x is not null and length(x) >= 2
    )) as name_keys,
    coalesce(not list_bool_or(list_transform(class_names, x -> regexp_matches(
        x,
        '駅|停留場|停留所|信号場|学校|大学|カレッジ|病院|医療|診療所|市区町村|町丁|大字|字$|^日本の(市|町|村|区)$|郡$|都市|集落|地区'
        || '|特別区|道路|インターチェンジ|ジャンクション|パーキングエリア|企業|組織|戦闘|廃|郵便局|警察署|消防|交番'
        || '|店$|屋$|レストラン|マンション|住宅|アパート'
    ))), false) as is_landmark_kind
from {{ ref('raw_wikidata') }}
