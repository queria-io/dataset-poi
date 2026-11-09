{# 食品の新規の許可日から決めた開業日は、法改正のあとの取り直しと区別できる日（food_permit_reissue_from より前）だけ #}
select poi_id, opened_on
from {{ ref('int_place_all') }}
where opened_on_basis = 'food_permit_new'
  and opened_on >= date '{{ var("food_permit_reissue_from") }}'
