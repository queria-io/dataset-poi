{# 細分類の決め方ごとの当たり具合。台帳・一覧の業種で決まった細分類（int_place_industry_candidate の段 1）を正解とし、
   同じ店に名称の規則（name）・AllThePlaces の分類（alltheplaces）・Overture の分類（overture）・Foursquare の分類（foursquare）が付けた細分類と比べる。
   1 行が決め方と細分類の組 1 つ。
   - predicted / predicted_correct: その決め方がこの細分類を付けた店（正解のある店）の数と、そのうち正解と同じ数。
     割ると適合率（付けた細分類がどれだけ当たっているか）
   - actual / actual_found: 正解がこの細分類の店のうち、その決め方が何かを付けた数と、正解と同じものを付けた数。
     割ると再現率（その細分類の店をどれだけ拾えているか）
   正解の側は台帳・一覧を持つ店に限られ、業種も台帳・一覧のあるもの（飲食・理美容・宿泊・医療・介護・教育など）に偏る。 #}

with candidate as (
    select * from {{ ref('int_place_industry_candidate') }}
),

truth as (
    select poi_id, any_value(industry_detail_code) as actual_code
    from candidate
    where rank = 1
    group by poi_id
),

guess as (
    select c.source, c.poi_id, c.industry_detail_code as predicted_code, t.actual_code
    from candidate as c
    join truth as t using (poi_id)
    where c.rank in (2, 3, 4, 5)
),

by_predicted as (
    select source, predicted_code as industry_detail_code, count(*) as predicted,
        count(*) filter (where predicted_code = actual_code) as predicted_correct
    from guess
    group by all
),

by_actual as (
    select source, actual_code as industry_detail_code, count(*) as actual,
        count(*) filter (where predicted_code = actual_code) as actual_found
    from guess
    group by all
)

select
    source,
    industry_detail_code,
    d.industry_detail_name,
    coalesce(p.predicted, 0) as predicted,
    coalesce(p.predicted_correct, 0) as predicted_correct,
    coalesce(a.actual, 0) as actual,
    coalesce(a.actual_found, 0) as actual_found
from by_predicted as p
full join by_actual as a using (source, industry_detail_code)
left join read_csv('reference/places/industry_detail.csv', header = true, all_varchar = true) as d using (industry_detail_code)
order by source, industry_detail_code
