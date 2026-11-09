{# 公開の place の台帳だけの飲食は、許可日が var('food_registry_only_max_years') 年以内か、ほかの根拠があるか、
   古い制度の許可（更新）で var('old_system_permit_valid_until') までのもの #}
select poi_id, permit_date_latest
from {{ ref('place') }}
where status = 'registry_only'
  and industry_code in ('76', '77')
  and publish_basis = 'registry'
  and permit_date_latest < current_date - interval {{ var('food_registry_only_max_years') }} year
  and not (coalesce(permit_application_types, '') like '%更新%'
           and current_date <= date '{{ var("old_system_permit_valid_until") }}')
