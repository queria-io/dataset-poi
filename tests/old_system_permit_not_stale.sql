{# 古い制度の許可（更新）を持つ店は、有効とみなす日までは年数で外さない #}
select poi_id
from {{ ref('int_place_all') }}
where coalesce(permit_application_types, '') like '%更新%'
  and registry_stale
  and current_date <= date '{{ var("old_system_permit_valid_until") }}'
