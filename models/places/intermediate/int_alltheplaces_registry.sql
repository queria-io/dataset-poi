{# Overture の行と対応の付かない AllThePlaces の店を、台帳・一覧の店に当てたもの。
   人のいない設備を除いた店のうち、台帳・一覧の座標（町字の代表点までのものは使わない）から 250m 以内で、次のどれかに
   当たるものを同じ店とみなす。
   - 支店名まで含めた名称が台帳・一覧の名称と同じ店のものとみなせるか、含まれる（4 文字以上）
   - 電話番号が同じ
   - 100m 以内で、ブランド名が台帳・一覧の名称に含まれる（支店名の無い店と、支店名の書き方が違う店）
   1 行が AllThePlaces の店 1 つで、一番近い台帳・一覧の店を採る。当たった台帳・一覧の店は公式の店舗一覧
   （official_store_list）の根拠も持つ。1 つの台帳・一覧の店に複数の店が当たったら、place では一番近い店の ID を載せる。 #}

with atp as (
    select *
    from {{ ref('raw_alltheplaces') }}
    where not coalesce(is_unattended, false) and name_norm is not null
      and place_id not in (select alltheplaces_id from {{ ref('int_alltheplaces_match') }})
),

match as (
    select establishment_id, merged_into from {{ ref('int_registry_match') }}
    union all by name
    select establishment_id, merged_into from {{ ref('int_ai_match') }}
),

reg as (
    select
        md5('registry:' || coalesce(m.merged_into, r.establishment_id)) as poi_id,
        r.name_norm,
        r.name_core,
        r.has_brand,
        r.name_bigrams,
        r.phone_key,
        r.lat,
        r.lon
    from {{ ref('int_registry_establishment') }} as r
    left join match as m using (establishment_id)
    where r.is_valid and not r.is_coarse_location and r.lat is not null
),

pair as (
    select
        a.place_id as alltheplaces_id,
        a.brand as alltheplaces_brand,
        a.spider,
        r.poi_id,
        {{ distance_m('a.lat', 'a.lon', 'r.lat', 'r.lon') }} as distance_m,
        a.branch is not null and (
            {{ name_same('a.branch_', 'r.') }}
            or (length(a.branch_name_core) >= 4 and contains(r.name_norm, a.branch_name_core))
        ) as branch_same,
        a.phone_key is not null and a.phone_key = r.phone_key as phone_same,
        length(a.name_core) >= 2 and contains(r.name_norm, a.name_core) as brand_in_name
    -- 約 280m 四方の格子 3×3 の中だけを結合する。範囲の条件だけの結合は全国では終わらない
    from atp as a, range(-1, 2) as y(dy), range(-1, 2) as x(dx)
    join reg as r
        on floor(r.lat / 0.0025)::int = floor(a.lat / 0.0025)::int + dy
        and floor(r.lon / 0.003)::int = floor(a.lon / 0.003)::int + dx
    where abs(a.lat - r.lat) < 0.0025 and abs(a.lon - r.lon) < 0.003
)

select alltheplaces_id, alltheplaces_brand, spider, poi_id, round(distance_m, 1) as distance_m
from pair
where distance_m <= 250 and (branch_same or phone_same or (brand_in_name and distance_m <= 100))
qualify row_number() over (partition by alltheplaces_id order by distance_m, poi_id) = 1
