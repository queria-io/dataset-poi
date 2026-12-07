{# 正規化する電話番号の値（int_phone_lookup）。phones は Overture の半角スペース区切りの並び #}

select distinct phone, null as phones from {{ ref('stg_registry') }} where phone is not null
union
select distinct phone, null from {{ ref('stg_alltheplaces') }} where phone is not null
union
select distinct null, phones from {{ ref('stg_overture') }} where phones is not null
