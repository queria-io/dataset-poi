{# 範囲の都道府県の Overture の行は、places（台帳の店か map_only）か unverified_places か excluded_places のどれかに入る。
   台帳の店にまとめた店（merged）は、取った店と同じ Overture の行なので数えない #}
select s.overture_id
from {{ ref('int_overture_store') }} as s
where s.overture_id not in (select overture_id from {{ ref('int_place_all') }} where overture_id is not null)
  and s.overture_id not in (select overture_id from {{ ref('excluded_places') }})
  and s.overture_id not in (select overture_id from {{ ref('int_registry_overture') }})
