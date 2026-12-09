{# 細分類は中分類の内訳で、規則の細分類は名称の表（reference/places/industry_detail.csv）にある #}
select poi_id, industry_code, industry_detail_code
from {{ ref('places') }}
where industry_detail_code is not null
  and (industry_code is null or left(industry_detail_code, 2) <> industry_code)
union all
select null, null, c.industry_detail_code
from (
    select industry_detail_code
    from read_csv('reference/places/industry_detail_rule.csv', header = true, all_varchar = true)
    union
    select industry_detail_code
    from read_csv('reference/places/overture_industry_detail.csv', header = true, all_varchar = true)
    union
    select industry_detail_code
    from read_csv('reference/places/alltheplaces_category_industry.csv', header = true, all_varchar = true)
    where industry_detail_code is not null
) as c
where c.industry_detail_code not in (
    select industry_detail_code from read_csv('reference/places/industry_detail.csv', header = true, all_varchar = true)
)
