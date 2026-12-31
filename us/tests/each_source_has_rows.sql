{# どの郡か市のどの一覧も空でない #}
select s.source, s.state_code
from (values ('nyc_restaurants', '36'), ('ny_food_stores', '36'), ('snap_retailers', '36'), ('la_food_facilities', '06'), ('sf_businesses', '06'), ('snap_retailers', '06')) as s(source, state_code)
where (s.source, s.state_code) not in (select (source, left(county_code, 2)) from {{ ref('establishments') }} where is_listed)
