{# 台帳の許可・届出の 1 件ごとに、どの店にまとめるか（establishment_id）と、飲食店営業か・有効かを付ける。
   飲食店営業（旧法の喫茶店営業を含む）の許可だけを is_food_service にし、集団給食と自動車（キッチンカー）を除く。
   渋谷区は業種が空なので、届出を除いた許可をすべて残す（菓子製造業などの許可が混ざる）。
   有効期限の列が無い台帳（世田谷区・品川区・多摩）は、載っている許可を有効とみなす。
   同じ区市町村で、名称（name_norm）と住所（町名と番地）が同じ許可を 1 店とする。 #}

select
    md5(concat_ws('|', city_code, name_norm, address_key)) as establishment_id,
    *
from (
    select
        *,
        case
            when business_type is null then permit_type = '許可'
            else (business_type like '飲食店営業%' or business_type like '喫茶店営業%')
                and business_type not like '%集団給食%'
                and business_type not like '%自動車%'
        end as is_food_service,
        expire_date is null or expire_date >= current_date as is_valid,
        coalesce(address_town || ':' || array_to_string(address_numbers, '-'), address, '') as address_key
    from {{ ref('raw_registry') }}
    where city_code is not null and name_norm is not null
)
