{# 範囲の都道府県の AllThePlaces の行（stg_alltheplaces）に、正規化した名称（ブランド名と、ブランド名＋支店名）と電話番号の列を足したもの #}

select
    a.*,
    {{ name_lookup_columns('n') }},
    {{ name_lookup_columns('n2', 'branch_') }},
    p.phone_key
from {{ ref('stg_alltheplaces') }} as a
left join {{ ref('int_name_lookup') }} as n on n.pref_code = a.pref_code and n.name = coalesce(a.brand, a.name)
left join {{ ref('int_name_lookup') }} as n2
    on n2.pref_code = a.pref_code and n2.name = coalesce(a.brand, a.name) || coalesce(a.branch, '')
left join {{ ref('int_phone_lookup') }} as p on p.phone = a.phone
