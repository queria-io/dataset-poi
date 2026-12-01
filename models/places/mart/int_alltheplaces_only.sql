{# Overture の行とも台帳・一覧の店とも対応の付かない AllThePlaces の店。place に status = official_store の行として載せる。
   人のいない設備と、ブランドも名称も無い店を除き、分類（category_key=category）から産業分類の中分類が決まる店だけを残す
   （reference/places/alltheplaces_category_industry.csv）。範囲は範囲の都道府県の区市町村。
   同じ名称（AllThePlaces の name）の店が 50m 以内に複数あれば 1 つにする（同じ販売店が扱うブランドごとに載る自動車の店）。 #}

with industry as (
    select * from read_csv('reference/places/alltheplaces_category_industry.csv', header = true, all_varchar = true)
),

atp as (
    select a.*, i.industry_code
    from {{ ref('stg_alltheplaces') }} as a
    join industry as i on i.category = a.category_key || '=' || a.category
    -- ブランドも名称も無い店（支店名だけの店）は、どの店か分からないので載せない
    where not coalesce(a.is_unattended, false) and a.lat is not null and a.name_norm is not null
      and a.city_code is not null
      and a.place_id not in (select alltheplaces_id from {{ ref('int_alltheplaces_match') }})
      and a.place_id not in (select alltheplaces_id from {{ ref('int_alltheplaces_registry') }})
)

select
    a.place_id as alltheplaces_id,
    a.spider,
    a.brand as alltheplaces_brand,
    a.category_key || '=' || a.category as alltheplaces_category,
    -- 支店名があればブランドと支店名、無ければ AllThePlaces の名称（自動車の販売店の「Volkswagen 日野万願寺」など）
    case when a.branch is not null and a.brand is not null then a.brand || ' ' || a.branch else coalesce(a.name, a.brand) end
        as name,
    a.address,
    a.phone,
    a.website,
    a.lat,
    a.lon,
    a.city_code,
    a.industry_code
from atp as a
where not exists (
    select 1 from atp as b
    where b.name = a.name and b.place_id < a.place_id
      and abs(b.lat - a.lat) < 0.0005 and abs(b.lon - a.lon) < 0.0006
      and {{ distance_m('a.lat', 'a.lon', 'b.lat', 'b.lon') }} <= 50
)
