{# places の出典の ID の列は、すべて place_source_ids にある #}
select p.poi_id, c.source, c.source_id
from {{ ref('places') }} as p
cross join lateral (
    values
        ('overture', p.overture_id),
        ('foursquare', p.foursquare_place_id),
        ('alltheplaces', p.alltheplaces_id),
        ('wikidata', p.wikidata_id),
        (p.list_source, p.list_code)
) as c (source, source_id)
where c.source_id is not null
  and not exists (
      select 1 from {{ ref('place_source_ids') }} as s
      where s.poi_id = p.poi_id and s.source = c.source and s.source_id = c.source_id
  )
