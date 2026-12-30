{# AllThePlaces（各社の公式の店舗一覧）の行のうち、ニューヨーク市かロサンゼルス郡を囲む範囲にあるもの。閉店日のある行と開店前の行は除く #}

select place_id, name, brand_name, brand_wikidata, branch, category, full_address, locality, postal_code, latitude, longitude,
    phone, website, opening_hours, source_url
from alltheplaces.places.world_places
where {{ in_area('latitude', 'longitude') }}
    and brand_name is not null and end_date is null and coalesce(name, '') not ilike '%coming soon%'
