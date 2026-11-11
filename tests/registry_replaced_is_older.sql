{# 入れ替わりの手がかりは、別の店の最初の許可日が、その店の最新の許可日より後のときだけ立つ #}
select r.establishment_id
from {{ ref('int_registry_replaced') }} as r
join {{ ref('int_registry_establishment') }} as e using (establishment_id)
where r.replaced_on <= e.permit_date_latest
