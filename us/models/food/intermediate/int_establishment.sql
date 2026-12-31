{# 5 つの一覧の今の行。SNAP だけは、登録の終わった店も履歴にある。
   キング郡の店は、シアトル市の中のものだけにする #}

select *, null::date as authorized_date, null::date as authorization_end_date, true as is_listed from {{ ref('stg_nyc_restaurants') }}
union all by name
select *, true as is_listed from {{ ref('stg_ny_food_stores') }}
union all by name
select *, true as is_listed from {{ ref('stg_la_food_facilities') }}
union all by name
select *, true as is_listed from {{ ref('stg_sf_businesses') }}
union all by name
select s.* from {{ ref('stg_snap_retailers') }} as s
where s.county_code <> '53033'
    or exists (from {{ ref('stg_county') }} as c where c.county_code = s.county_code and st_contains(c.geometry, st_point(s.longitude, s.latitude)))
