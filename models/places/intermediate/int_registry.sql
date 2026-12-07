{# 範囲の都道府県の台帳と公的な施設一覧（stg_registry）に、正規化した名称・住所・電話番号の列を足したもの。
   一覧の区市町村コードが政令指定都市の市のコード（学校の 27100 など）で、住所からその市の区が読めるときは区にする。
   Overture と区域は区のコードなので、市のコードのままだと突き合わせにも範囲にも入らない #}

with municipality as (
    select * from {{ ref('stg_municipality') }}
),
ward as (
    select city_code, regexp_extract(city_name, '^(.+?市).+区$', 1) as parent_name
    from municipality
    where regexp_matches(city_name, '^.+?市.+区$')
),
registry as (
    select
        r.* exclude (city_code, name_city_code),
        case
            when wa.parent_name = pm.city_name then a.address_city_code
            else coalesce(r.city_code, a.address_city_code, r.name_city_code)
        end as city_code
    from {{ ref('stg_registry') }} as r
    left join {{ ref('int_address_lookup') }} as a using (pref_code, address)
    left join ward as wa on wa.city_code = a.address_city_code
    left join municipality as pm on pm.city_code = r.city_code
)
select
    registry.*,
    municipality.city_name,
    {{ name_lookup_columns('n') }},
    n.name_romaji,
    a.address_town,
    a.address_numbers,
    a.address_text,
    case when registry.city_code like '131%' then p.phone_key_ward else p.phone_key end as phone_key
from registry
left join municipality on municipality.city_code = registry.city_code
left join {{ ref('int_name_lookup') }} as n on n.pref_code = registry.pref_code and n.name = registry.name
left join {{ ref('int_address_lookup') }} as a on a.pref_code = registry.pref_code and a.address = registry.address
left join {{ ref('int_phone_lookup') }} as p on p.phone = registry.phone
