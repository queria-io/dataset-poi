{# place_unverified の行は根拠を持たず、営業中かどうかも決めない（is_open は NULL） #}
select poi_id
from {{ ref('place_unverified') }}
where publish_basis is not null or len(evidence) > 0 or is_open is not null
