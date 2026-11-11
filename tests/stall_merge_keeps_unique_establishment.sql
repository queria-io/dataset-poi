{# 同じ施設の売店をまとめても、店（establishment_id）は 1 つの区市町村に 1 行 #}
select establishment_id
from {{ ref('int_registry_establishment') }}
group by establishment_id
having count(*) > 1
