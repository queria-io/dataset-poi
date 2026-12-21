{# places の店は、どれも今の状態の行を place_history に 1 つ持つ #}
select p.poi_id
from {{ ref('places') }} as p
anti join (select poi_id from {{ ref('place_history') }} where valid_to is null) as h using (poi_id)
