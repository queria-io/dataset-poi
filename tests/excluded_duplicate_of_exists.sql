{# Overture のデータセットが重複とした行の duplicate_of は、place・place_unverified・place_excluded のどれかの行を指す #}
select e.poi_id, e.duplicate_of
from {{ ref('place_excluded') }} as e
where e.duplicate_of is not null
  and e.duplicate_of not in (select poi_id from {{ ref('int_place_all') }})
  and e.duplicate_of not in (select poi_id from {{ ref('place_excluded') }})
