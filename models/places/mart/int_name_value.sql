{# 正規化する名称の値。都道府県ごとに 1 度だけ計算する（int_name_lookup） #}

select distinct pref_code, name from (
    select pref_code, name from {{ ref('stg_registry') }}
    union all select pref_code, coalesce(name_ja, name) from {{ ref('stg_overture') }}
    union all select pref_code, name from {{ ref('stg_overture') }}
    union all select pref_code, coalesce(brand, name) from {{ ref('stg_alltheplaces') }}
    union all select pref_code, coalesce(brand, name) || coalesce(branch, '') from {{ ref('stg_alltheplaces') }}
    union all select pref_code, name from {{ ref('stg_overture_history') }}
)
where name is not null and pref_code in ({{ poi_codes() }})
