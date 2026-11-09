{# 台帳のある区市町村の Overture の行は、place（台帳の店か map_only）か place_unverifiedか place_excluded のどちらかに入る。
   台帳の店にまとめた店（merged）は、取った店と同じ Overture の行なので数えない #}
select s.overture_id
from {{ ref('int_overture_store') }} as s
where s.overture_id not in (select overture_id from {{ ref('int_place_all') }} where overture_id is not null)
  and s.overture_id not in (select overture_id from {{ ref('place_excluded') }})
  and s.overture_id not in (select overture_id from {{ ref('int_registry_overture') }})
