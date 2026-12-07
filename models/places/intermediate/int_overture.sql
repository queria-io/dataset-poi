{# 範囲の都道府県の Overture の行（stg_overture）に、正規化した名称・住所・電話番号の列を足したもの #}

with ward as (
    select city_code, regexp_extract(city_name, '^(.+?市).+区$', 1) as parent_name
    from {{ ref('stg_municipality') }}
    where regexp_matches(city_name, '^.+?市.+区$')
)
select
    o.*,
    {{ name_lookup_columns('n') }},
    {{ name_lookup_columns('n2', 'alt_') }},
    n.name_romaji,
    -- 住所（無ければ address_locality）の頭の区市町村名から読んだコード。位置の区市町村（city_code）と
    -- 食い違う行を見分ける。同じ政令指定都市の別の区のときは、区境の近くの書き方の揺れとして位置の区にそろえる
    case
        when wa.parent_name = wc.parent_name then o.city_code
        else coalesce(a.address_city_code, l.address_city_code)
    end as address_city_code,
    a.address_town,
    a.address_numbers,
    p.phone_keys
from {{ ref('stg_overture') }} as o
left join {{ ref('int_name_lookup') }} as n on n.pref_code = o.pref_code and n.name = coalesce(o.name_ja, o.name)
left join {{ ref('int_name_lookup') }} as n2 on n2.pref_code = o.pref_code and n2.name = o.name
left join {{ ref('int_address_lookup') }} as a on a.pref_code = o.pref_code and a.address = o.address
left join {{ ref('int_address_lookup') }} as l on l.pref_code = o.pref_code and l.address = o.address_locality
left join ward as wa on wa.city_code = coalesce(a.address_city_code, l.address_city_code)
left join ward as wc on wc.city_code = o.city_code
left join {{ ref('int_phones_lookup') }} as p on p.phones = o.phones
