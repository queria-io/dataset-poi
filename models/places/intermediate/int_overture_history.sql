{# Overture の過去のリリースの点（stg_overture_history）に、正規化した名称の列を足したもの #}

select h.id, h.name, h.basic_category, h.latitude, h.longitude, h.release, {{ name_lookup_columns('n') }}
from {{ ref('stg_overture_history') }} as h
left join {{ ref('int_name_lookup') }} as n on n.pref_code = h.pref_code and n.name = h.name
