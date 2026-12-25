{# Wikidata の項目に、名前を比べる形（name_keys）と、landmark に足してよい種類か（is_landmark_kind）を足す。
   行政区画・町や字・駅・学校・病院・道路・企業・店・住まいなどは、ほかの一覧や住所の検索が持つので足さない（既存の行への QID には使う）。
   種類（P31）の名前が無い項目は何の場所か分からないので足さない。
   範囲の区市町村にある、座標と日本語の名前のある項目を読む。座標は推奨のランクを先に採る #}

with coord as (
    select id, latitude as lat, longitude as lon
    from wikidata.items.statements
    where property = 'P625' and snak_type = 'value' and rank <> 'deprecated' and latitude is not null
    qualify row_number() over (partition by id order by rank = 'preferred' desc, ordinal) = 1
),
class as (
    select s.id, list_sort(list(distinct s.value)) as classes,
        list_sort(list(distinct l.text) filter (where l.text is not null)) as class_names
    from wikidata.items.statements as s
    left join wikidata.items.labels as l on l.id = s.value and l.language = 'ja' and l.kind = 'label'
    where s.property = 'P31' and s.rank <> 'deprecated'
    group by s.id
),
-- 廃止・解体の日（P576）か閉鎖の日（P3999）のある項目
closed as (
    select distinct id from wikidata.items.statements
    where property in ('P576', 'P3999') and rank <> 'deprecated'
),
alias as (
    select id, list(text order by ordinal) as aliases
    from wikidata.items.labels
    where language = 'ja' and kind = 'alias'
    group by id
),
item as (
    select
        i.id as wikidata_id, i.label_ja as name, coalesce(alias.aliases, []) as aliases, area.city_code, c.lat, c.lon,
        coalesce(class.classes, []) as classes, coalesce(class.class_names, []) as class_names,
        i.sitelink_count, j.id is not null as has_jawiki, closed.id is not null as is_closed
    from coord as c
    join wikidata.items.items as i using (id)
    join {{ poi_area() }} as area on st_contains(area.geometry, st_point(c.lon, c.lat))
    left join class using (id)
    left join alias using (id)
    left join closed using (id)
    left join (select distinct id from wikidata.items.sitelinks where site = 'jawiki') as j using (id)
    where i.label_ja is not null
)

select
    *,
    list_distinct(list_filter(
        list_transform(list_prepend(name, aliases), lambda x: {{ name_key('x') }}),
        lambda x: x is not null and length(x) >= 2
    )) as name_keys,
    coalesce(not list_bool_or(list_transform(class_names, lambda x: regexp_matches(
        x,
        '駅|停留場|停留所|信号場|学校|大学|カレッジ|病院|医療|診療所|市区町村|町丁|大字|字$|^日本の(市|町|村|区)$|郡$|都市|集落|地区'
        || '|特別区|道路|インターチェンジ|ジャンクション|パーキングエリア|企業|組織|戦闘|廃|郵便局|警察署|消防|交番'
        || '|店$|屋$|レストラン|マンション|住宅|アパート'
    ))), false) as is_landmark_kind
from item
