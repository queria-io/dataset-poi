{# 店ごとの実在の裏付け。同じ店とみなした Foursquare の行と、独立した出典の一覧（existence_sources）を持つ。
   places と unverified_places が poi_id で結合する。
   Foursquare の行との対応は、電話番号（0 から始まる 10〜11 桁）が同じで 500m 以内か、名称が同じで 100m 以内。
   1 店に複数の行が対応したら、閉店でない行 > 配布元が確かめた日（date_refreshed）の新しい行 > 電話番号で対応した行 の順に 1 行を採る。
   出典は 1 つにつき 1 票で、次の順に並べる。
   - registry: 台帳か公的な施設一覧（evidence の registry・public_facility_list）
   - official_store_list: AllThePlaces（alltheplaces_id）
   - overture: 対応の付いた Overture の行。Overture が Foursquare から取り込んだ行は数えない。AllThePlaces から取り込んだ行は、
     official_store_list に数えた店では数えない（同じ出典を 2 票に数えないため）。取り込み元は source_datasets で見る。
     ライセンスでは見分けられない（Overture が付け足した属性の CDLA-Permissive-2.0 がどの行にも並ぶ）
   - foursquare: 対応の付いた Foursquare の行が閉店でない
   閉店の手がかり（Foursquare の date_closed・unresolved_flags）は票と別の列に持つ。 #}

with p as (
    select
        poi_id,
        name,
        latitude,
        longitude,
        evidence,
        alltheplaces_id,
        overture_id,
        {{ phone_digits('phone') }} as phone_key
    from {{ ref('int_place_all') }}
),
o as (
    select id as overture_id, string_split(coalesce(source_datasets, ''), ', ') as datasets
    from {{ ref('stg_overture') }}
),
f as (
    select *, {{ phone_digits('tel') }} as phone_key
    from {{ ref('stg_foursquare') }}
),
pair as (
    select p.poi_id, f.*, 'phone' as foursquare_match_rule
    from p
    join f on f.phone_key = p.phone_key
    where length(p.phone_key) between 10 and 11 and p.phone_key like '0%'
        and {{ distance_m('p.latitude', 'p.longitude', 'f.latitude', 'f.longitude') }} <= 500
    union all by name
    select p.poi_id, f.*, 'name' as foursquare_match_rule
    from p
    join f on f.name = p.name
    where {{ distance_m('p.latitude', 'p.longitude', 'f.latitude', 'f.longitude') }} <= 100
),
best as (
    select *
    from pair
    qualify row_number() over (
        partition by poi_id
        order by date_closed is null desc, date_refreshed desc nulls last, foursquare_match_rule = 'phone' desc, fsq_place_id
    ) = 1
)
select
    p.poi_id,
    b.fsq_place_id as foursquare_place_id,
    b.foursquare_match_rule,
    b.date_created as foursquare_created_on,
    b.date_refreshed as foursquare_refreshed_on,
    b.date_closed as foursquare_closed_on,
    nullif(array_to_string(b.unresolved_flags, ', '), '') as foursquare_flags,
    b.category_label as foursquare_category,
    list_filter([
        case when list_has_any(p.evidence, ['registry', 'public_facility_list']) then 'registry' end,
        case when p.alltheplaces_id is not null then 'official_store_list' end,
        case
            when p.overture_id is not null
                and not coalesce(list_contains(o.datasets, 'Foursquare'), false)
                and not (p.alltheplaces_id is not null and coalesce(list_contains(o.datasets, 'AllThePlaces'), false))
            then 'overture'
        end,
        case when b.fsq_place_id is not null and b.date_closed is null then 'foursquare' end
    ], lambda x: x is not null) as existence_sources
from p
left join best as b using (poi_id)
left join o on o.overture_id = p.overture_id
