{# 正規化する住所の値。都道府県ごとに 1 度だけ計算する（int_address_lookup） #}

select distinct pref_code, address from (
    select pref_code, address from {{ ref('stg_registry') }}
    union all select pref_code, address from {{ ref('stg_overture') }}
    union all select pref_code, address_locality from {{ ref('stg_overture') }}
)
where address is not null and pref_code in ({{ poi_codes() }})
