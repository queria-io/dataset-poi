-- 営業する区域だけを住所に書いた食品の許可（キッチンカー・露店など）は、店として載せない
select address
from {{ ref('int_registry_permit') }}
where is_store and registry_kind = 'food'
    and regexp_matches(address, '^[^0-9０-９]*(市内一円|県内一円|県内全域|保健所管内)$')
