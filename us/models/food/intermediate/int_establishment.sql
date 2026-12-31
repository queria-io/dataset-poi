{# 5 つの一覧の今の行。SNAP だけは、登録の終わった店も履歴にある #}

select *, null::date as authorized_date, null::date as authorization_end_date, true as is_listed from {{ ref('stg_nyc_restaurants') }}
union all by name
select *, true as is_listed from {{ ref('stg_ny_food_stores') }}
union all by name
select *, true as is_listed from {{ ref('stg_la_food_facilities') }}
union all by name
select *, true as is_listed from {{ ref('stg_sf_businesses') }}
union all by name
select * from {{ ref('stg_snap_retailers') }}
