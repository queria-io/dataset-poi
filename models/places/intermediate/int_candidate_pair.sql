{# 台帳の店と Overture の行の、同じ店かもしれない組。組の作り方は 5 つで、どれかに当たる組を集める。
   - near: 台帳の座標から約 200m 四方の格子 3×3 の中
   - coarse: 台帳の座標が町字の代表点まで（粗い）の店は、約 800m 以内で屋号が同じ
   - same_address: 同じ区市町村で、町名と番地（丁目・番地まで）が同じ。台帳に座標の無い店もここで拾う
   - same_numbers: 同じ区市町村で番地の数字が同じで、600m 以内。Overture の住所がローマ字で町名が読めないとき
   - same_phone: 電話番号が同じ
   組ごとに、電話番号・住所・名称・ローマ字の比べた結果を持たせ、どれも当たらない組は落とす。
   どの組を同じ店とするかは int_registry_match が決める。 #}

with reg as (
    select * from {{ ref('int_registry_establishment') }}
),

ov as (
    select * from {{ ref('int_overture_place') }}
),

reg_cell as (
    select r.establishment_id, floor(r.lat / 0.002)::int + dy as cell_y, floor(r.lon / 0.0025)::int + dx as cell_x
    from reg as r, range(-1, 2) as y(dy), range(-1, 2) as x(dx)
    where r.lat is not null
),

near as (
    select c.establishment_id, o.id as overture_id
    from reg_cell as c
    join ov as o using (cell_y, cell_x)
),

-- coarse は約 800m 四方の格子 3×3 の中で屋号を比較する。チェーンの屋号は全国で数万行あり、屋号だけで結合すると組が膨らむ
coarse_reg as (
    select r.establishment_id, r.name_core, r.lat, r.lon,
        floor(r.lat / 0.0075)::int + dy as coarse_y, floor(r.lon / 0.009)::int + dx as coarse_x
    from reg as r, range(-1, 2) as y(dy), range(-1, 2) as x(dx)
    where r.is_coarse_location and r.has_brand
),

coarse_ov as (
    select o.id, o.name_core, o.alt_name_core, o.latitude, o.longitude,
        floor(o.latitude / 0.0075)::int as coarse_y, floor(o.longitude / 0.009)::int as coarse_x
    from ov as o
),

coarse as (
    select r.establishment_id, o.id as overture_id
    from coarse_reg as r
    join coarse_ov as o using (name_core, coarse_y, coarse_x)
    where abs(o.latitude - r.lat) < 0.0075 and abs(o.longitude - r.lon) < 0.009
    union all
    select r.establishment_id, o.id as overture_id
    from coarse_reg as r
    join coarse_ov as o on o.alt_name_core = r.name_core and o.coarse_y = r.coarse_y and o.coarse_x = r.coarse_x
    where abs(o.latitude - r.lat) < 0.0075 and abs(o.longitude - r.lon) < 0.009
),

same_address as (
    -- 数字の先頭 2 つ（丁目と番地、丁目の無い所は番地と枝番）が同じ。数字が 1 つだけの住所はどちらも 1 つのとき
    select r.establishment_id, o.id as overture_id
    from reg as r
    join ov as o
        on o.city_code = r.city_code
        and o.address_town = r.address_town
        and o.address_numbers[1] = r.address_numbers[1]
        and coalesce(o.address_numbers[2], '') = coalesce(r.address_numbers[2], '')
    where r.address_town <> '?'
),

same_numbers as (
    select r.establishment_id, o.id as overture_id
    from reg as r
    join ov as o
        on o.city_code = r.city_code
        and o.address_numbers[1] = r.address_numbers[1]
        and coalesce(o.address_numbers[2], '') = coalesce(r.address_numbers[2], '')
    where r.lat is not null
      and abs(o.latitude - r.lat) < 0.0055 and abs(o.longitude - r.lon) < 0.0067
      -- 番地が 1 つだけの住所（「御岳山148」と「148 Mitakesan」）は、2 桁以上のときに限る
      and (len(r.address_numbers) >= 2 or length(r.address_numbers[1]) >= 2)
),

same_phone as (
    select r.establishment_id, p.id as overture_id
    from reg as r
    join (select id, unnest(phone_keys) as phone_key from ov) as p using (phone_key)
),

-- Overture の点と台帳の店を合わせて 3 つ以上が持つ番号。百貨店・駅ビルの代表番号や本部の番号で、電話番号だけでは店を決められない
shared_phone as (
    select phone_key
    from (
        select unnest(phone_keys) as phone_key, id from ov
        union all
        select phone_key, establishment_id from reg where phone_key is not null
    )
    group by phone_key
    having count(distinct id) >= 3
),

-- 組の重複は、比較して残った組だけで除く。全国では near だけで数億組になり、比較する前に distinct を取ると
-- 一時ファイルが数十 GB になる
pair as (
    select establishment_id, overture_id
    from (
        select * from near
        union all select * from coarse
        union all select * from same_address
        union all select * from same_numbers
        union all select * from same_phone
    )
),

{%- set address_equal -%}
    coalesce(
        o.city_code = r.city_code
        and r.address_town <> '?' and o.address_town = r.address_town
        and o.address_numbers[1] = r.address_numbers[1]
        and coalesce(o.address_numbers[2], '') = coalesce(r.address_numbers[2], ''),
        false
    )
{%- endset %}

compared as (
    select
        p.establishment_id,
        p.overture_id,
        r.city_code,
        o.city_code as overture_city_code,
        r.is_valid,
        r.lat is null as registry_has_no_location,
        r.is_coarse_location as registry_location_is_coarse,
        o.is_host as overture_is_host,
        case when r.lat is not null
            then {{ distance_m('r.lat', 'r.lon', 'o.latitude', 'o.longitude') }}
        end as distance_m,
        coalesce(list_contains(o.phone_keys, r.phone_key), false) as phone_equal,
        coalesce(r.phone_key in (select phone_key from shared_phone), false) as phone_is_shared,
        {{ address_equal }} as address_equal,
        coalesce(
            o.address_numbers[1] = r.address_numbers[1]
            and coalesce(o.address_numbers[2], '') = coalesce(r.address_numbers[2], '')
            and (len(r.address_numbers) >= 2 or length(r.address_numbers[1]) >= 2),
            false
        ) as address_numbers_equal,
        -- どちらの住所も町名と番地が読めて、町名か番地（数字の先頭 2 つ）が食い違う
        coalesce(
            r.address_town <> '?' and o.address_town <> '?'
            and (o.address_town <> r.address_town
                or (len(r.address_numbers) >= 2 and len(o.address_numbers) >= 2
                    and o.address_numbers[:2] <> r.address_numbers[:2])),
            false
        ) as address_conflict,
        {{ name_equal('r.', 'o.') }} or {{ name_equal('r.', 'o.alt_') }} as name_equal,
        {{ name_same('r.', 'o.', address_equal) }} or {{ name_same('r.', 'o.alt_', address_equal) }} as name_same,
        {{ romaji_same('r.', 'o.') }} or {{ romaji_same('r.', 'o.alt_') }} as romaji_same,
        r.name_norm as registry_name_norm,
        r.name_core as registry_name_core,
        o.name_core as overture_name_core,
        o.alt_name_core as overture_alt_name_core,
        o.latitude as overture_latitude,
        o.longitude as overture_longitude
    from pair as p
    join reg as r using (establishment_id)
    join ov as o on o.id = p.overture_id
)

select *
from compared
where phone_equal or name_same or romaji_same
qualify row_number() over (partition by establishment_id, overture_id) = 1
