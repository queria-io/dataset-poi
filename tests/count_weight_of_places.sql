-- 店の数を数えるときの重みは 0〜1。飲食店でない店は、閉店なら 0、ほかは 1
select poi_id, status, industry_code, count_weight
from {{ ref('places') }}
where count_weight is null
    or count_weight not between 0 and 1
    or (coalesce(industry_code, '') not in ('76', '77') and count_weight <> (status <> 'closed')::int)
