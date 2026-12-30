{# 3 つの一覧のどれも空でない #}
select s.source
from (values ('nyc_restaurants'), ('ny_food_stores'), ('snap_retailers')) as s(source)
where s.source not in (select source from {{ ref('establishments') }} where is_listed)
