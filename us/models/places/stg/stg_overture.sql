{# Overture Maps の行のうち、ニューヨーク市かロサンゼルス郡を囲む範囲にあるもの #}

select id, name, basic_category, taxonomy_primary, confidence, operating_status, full_address, locality, postal_code, latitude, longitude,
    phones, websites, sources
from overturemaps.places.world_places
where country = 'US' and name is not null
    and {{ in_area('latitude', 'longitude') }}
