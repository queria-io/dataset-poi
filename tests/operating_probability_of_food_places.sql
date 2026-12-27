-- 飲食店の営業している見込みは 0〜1。台帳のある区市町村で台帳に無い地図の店と、飲食店でない店だけが NULL
select poi_id, status, publish_basis, operating_probability
from {{ ref('places') }}
where operating_probability not between 0 and 1
    or (operating_probability is null) <> (coalesce(industry_code, '') not in ('76', '77') or registry_unlisted)
