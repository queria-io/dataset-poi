{# 閉店の手がかりが無いのに、一覧が作られた後に許可の期限が来ただけの店を closed にしていない #}
select p.poi_id, p.permit_expire_date
from {{ ref('int_place_all') }} as p
join {{ ref('int_registry_match') }} as m on m.overture_id = p.overture_id and m.role = 'expired'
join {{ ref('int_registry_establishment') }} as r using (establishment_id)
join {{ ref('int_overture_store') }} as s on s.overture_id = p.overture_id
where p.status = 'closed'
    and r.is_expired_after_list
    and not s.has_closed_signal
    and not s.not_in_official_list
