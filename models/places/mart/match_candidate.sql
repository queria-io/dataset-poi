{# AI に同じ店かを判定させる組の候補。1 行が組 1 つ。
   電話番号・名称・読みのどれでも対応の付かなかった有効な台帳の店と、近くにある、
   どの台帳の店とも対応の付かない Overture の行の組。Overture の行は、食品の台帳の店には飲食店（産業分類の中分類 76・77）・
   飲食料品小売（58）と分類の無いもの、それ以外の店（環境衛生の台帳の理容所・美容所・クリーニング所・旅館と、
   公的な施設一覧の介護事業所・学校・保育所・公共施設）には店と同じ中分類（75・78・81・85）と分類の無いものに限る。
   産業分類の無い店（公共施設）は、分類の無い Overture の行だけ。
   - 23 区（japan_facilities の台帳）: 50m 以内で、台帳の店ごとに近い順に 3 件まで。都心では 50m 以内に数十の点がある
   - 多摩・島しょ（都の台帳）: 300m 以内で、近い順に 10 件まで。都の台帳の座標は住所から求めたもので、
     Overture の位置から 150〜300m ずれていることが多い
   名称・住所・分類を並べてあるので、このまま判定に渡せる。判定は scripts/ai_judge.py が行い、結果は
   int_ai_match が読む。判定の結果で place の registry_only が confirmed になっても、この表の組は残る。 #}

with registry_only as (
    select md5('registry:' || r.establishment_id) as poi_id, r.*
    from {{ ref('int_registry_establishment') }} as r
    where r.is_valid and r.lat is not null
      and r.establishment_id not in (select establishment_id from {{ ref('int_registry_match') }})
),

ov as (
    select *
    from {{ ref('int_overture_place') }}
    where id not in (select overture_id from {{ ref('int_registry_match') }})
),

reg_cell as (
    select r.poi_id, floor(r.lat / 0.002)::int + dy as cell_y, floor(r.lon / 0.0025)::int + dx as cell_x
    from registry_only as r, range(-2, 3) as y(dy), range(-2, 3) as x(dx)
)

select
    r.poi_id as registry_poi_id,
    o.id as overture_id,
    r.city_code,
    r.name as registry_name,
    r.address as registry_address,
    r.business_types as registry_business_types,
    r.is_coarse_location as registry_location_is_coarse,
    coalesce(o.name_ja, o.name) as overture_name,
    o.address as overture_address,
    o.basic_category as overture_basic_category,
    o.industry_code as overture_industry_code,
    round({{ distance_m('r.lat', 'r.lon', 'o.latitude', 'o.longitude') }}, 1) as distance_m
from reg_cell as c
join registry_only as r using (poi_id)
join ov as o on o.cell_y = c.cell_y and o.cell_x = c.cell_x
where (o.industry_code is null
        or (r.registry_kinds like '%food%' and o.industry_code in ('76', '77', '58'))
        or (r.registry_kinds not like '%food%' and o.industry_code = r.industry_code))
  and {{ distance_m('r.lat', 'r.lon', 'o.latitude', 'o.longitude') }}
    <= case when r.registry_source = 'metro_tokyo' then 300 else 50 end
qualify row_number() over (partition by r.poi_id order by distance_m, o.id)
    <= case when r.registry_source = 'metro_tokyo' then 10 else 3 end
order by r.poi_id, distance_m
