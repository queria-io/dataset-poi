{# 1 行 1 店。保健所の飲食店営業の許可と Overture の行を突き合わせた結果を、状態（status）ごとに持つ。
   - confirmed: 有効な許可があり、Overture と対応が付いた。位置・分類・Web サイトは Overture、名称・住所は台帳
   - registry_only: 有効な許可があり、Overture に無い。位置は台帳の座標
   - closed: 期限切れの許可にだけ対応が付いた Overture の行
   - unverified: 台帳と対応の付かない Overture の行のうち、飲食店（産業分類の中分類 76・77）のもの
   confirmed には、電話番号・名称・ローマ字で対応の付かなかった店を AI の判定で Overture に当てたもの
   （match_rule = ai）も入る。営業中とみなすのは confirmed と registry_only（is_open）。
   状態とは別に、閉店の手がかりを closure_signal に持つ。手がかりが立っても状態は変えない。
   - overture_dropped: 店と同じ店に見える Overture の点が、前のリリースにあって最新のリリースから消えた
   - website_not_found: Overture の Web サイトが 404 / 410 か、ドメインが引けない（載せ先のページは見ない）
   - registry_dropped: 前のビルドで対応していた台帳の店が、今の台帳に無いか有効でなくなった
   範囲は台帳のある区市町村だけで、Overture の行もその区市町村に入るものだけを持つ。 #}

with reg as (
    select * from {{ ref('int_registry_establishment') }}
),

ov as (
    select * from {{ ref('raw_overture') }}
),

-- 電話番号・名称・ローマ字で付いた対応と、AI の判定で付いた対応
match as (
    select * from {{ ref('int_registry_match') }}
    union all by name
    select * from {{ ref('int_ai_match') }}
),

-- まとめた店（同じ店の別の許可）の許可の数・業種・日付・出典を、取った店に足す
merged as (
    select
        m.merged_into as establishment_id,
        sum(r.permit_count) as permit_count,
        string_agg(r.business_types, ' / ') as business_types,
        max(r.permit_date_latest) as permit_date_latest,
        max(r.expire_date_latest) as expire_date_latest,
        string_agg(r.registry_sources, ' / ') as registry_sources,
        string_agg(r.registry_license_ids, ', ') as registry_license_ids
    from match as m
    join reg as r using (establishment_id)
    where m.role = 'merged'
    group by all
),

registry_row as (
    select
        r.*,
        m.overture_id,
        m.match_rule,
        m.distance_m as match_distance_m,
        case when m.overture_id is not null then 'confirmed' else 'registry_only' end as status,
        r.permit_count + coalesce(g.permit_count, 0) as total_permit_count,
        {{ distinct_join("concat_ws(' / ', r.business_types, g.business_types)", ' / ') }} as all_business_types,
        greatest(r.permit_date_latest, g.permit_date_latest) as all_permit_date_latest,
        greatest(r.expire_date_latest, g.expire_date_latest) as all_expire_date_latest,
        {{ distinct_join("concat_ws(' / ', r.registry_sources, g.registry_sources)", ' / ') }} as all_registry_sources,
        {{ distinct_join("concat_ws(', ', r.registry_license_ids, g.registry_license_ids)", ', ') }} as all_registry_license_ids
    from reg as r
    left join match as m on m.establishment_id = r.establishment_id and m.role = 'matched'
    left join merged as g on g.establishment_id = r.establishment_id
    where r.is_valid
      and r.establishment_id not in (select establishment_id from match where role = 'merged')
),

closed_row as (
    select r.*, m.overture_id, m.match_rule, m.distance_m as match_distance_m, 'closed' as status,
        r.permit_count as total_permit_count, r.business_types as all_business_types,
        r.permit_date_latest as all_permit_date_latest, r.expire_date_latest as all_expire_date_latest,
        r.registry_sources as all_registry_sources, r.registry_license_ids as all_registry_license_ids
    from match as m
    join reg as r using (establishment_id)
    where m.role = 'expired'
),

scope as (
    select distinct city_code from reg
),

unverified_row as (
    select o.id as overture_id, 'unverified' as status
    from ov as o
    where o.city_code in (select city_code from scope)
      and o.industry_code in ('76', '77')
      and not o.is_unattended
      and o.id not in (select overture_id from match)
),

-- 前のビルドで有効な台帳の店と対応していた Overture の点のうち、その店が今の台帳に無いか有効でなくなったもの
registry_gone as (
    select distinct s.overture_id
    from read_csv(
        'reference/history/place_*.csv',
        header = true,
        columns = {'poi_id': 'varchar', 'status': 'varchar', 'overture_id': 'varchar', 'overture_release': 'varchar'}
    ) as s
    where s.status = 'confirmed'
      and s.poi_id not in (select md5('registry:' || establishment_id) from reg where is_valid)
),

place as (
    select
        md5('registry:' || x.establishment_id) as poi_id,
        x.status,
        x.city_code,
        x.name,
        x.name_romaji,
        x.address,
        x.phone,
        x.lat as registry_latitude,
        x.lon as registry_longitude,
        x.is_coarse_location as registry_location_is_coarse,
        x.all_business_types as business_types,
        x.total_permit_count as permit_count,
        x.all_permit_date_latest as permit_date_latest,
        x.all_expire_date_latest as permit_expire_date,
        x.all_registry_sources as registry_sources,
        x.all_registry_license_ids as registry_license_ids,
        x.overture_id,
        x.match_rule,
        x.match_distance_m
    from (select * from registry_row union all by name select * from closed_row) as x
    union all by name
    select
        md5('overture:' || u.overture_id) as poi_id,
        u.status,
        u.overture_id
    from unverified_row as u
)

select
    p.poi_id,
    p.status,
    p.status in ('confirmed', 'registry_only') as is_open,
    coalesce(p.city_code, o.city_code) as city_code,
    {{ local_government_code('coalesce(p.city_code, o.city_code)') }} as local_government_code,
    coalesce(p.name, o.name_ja, o.name) as name,
    coalesce(p.name_romaji, o.name_romaji) as name_romaji,
    coalesce(p.address, o.address) as address,
    -- confirmed は Overture の位置を採る。台帳の座標は住所から求めたもので、町字の代表点までのものがある
    coalesce(o.latitude, p.registry_latitude) as latitude,
    coalesce(o.longitude, p.registry_longitude) as longitude,
    case when o.id is not null then 'overture' when p.registry_latitude is not null then 'registry' end as location_source,
    coalesce(p.phone, split_part(o.phones, ' ', 1)) as phone,
    o.websites,
    o.basic_category,
    o.industry_code,
    p.business_types,
    p.permit_count,
    p.permit_date_latest,
    p.permit_expire_date,
    p.registry_sources,
    p.registry_license_ids,
    p.overture_id,
    o.name as overture_name,
    o.confidence as overture_confidence,
    o.operating_status as overture_operating_status,
    o.source_licenses as overture_source_licenses,
    o.release as overture_release,
    -- Overture の点が最後に見えたリリース。対応する点があれば最新、無ければ消えた点が最後に見えたリリース
    case when o.id is not null then o.release else d.last_seen_release end as overture_last_seen_release,
    w.website_status,
    w.website_checked_at,
    w.website_final_url,
    nullif(concat_ws(', ',
        case when o.id is null and d.poi_id is not null then 'overture_dropped' end,
        -- domain_changed は手がかりにしない。抜き取りで営業中の店に立った 3 件は、どれもブランドやドメインの移行だった
        case when w.website_status = 'not_found' then 'website_not_found' end,
        case when g.overture_id is not null then 'registry_dropped' end
    ), '') as closure_signal,
    a.alltheplaces_id,
    a.alltheplaces_brand,
    p.match_rule,
    round(p.match_distance_m, 1) as match_distance_m,
    st_point(coalesce(o.longitude, p.registry_longitude), coalesce(o.latitude, p.registry_latitude)) as geometry
from place as p
left join ov as o on o.id = p.overture_id
left join {{ ref('int_alltheplaces_match') }} as a on a.overture_id = p.overture_id
left join (
    select poi_id, max(release) as last_seen_release from {{ ref('int_overture_dropped') }} group by poi_id
) as d on d.poi_id = p.poi_id
left join {{ ref('int_website_check') }} as w on w.overture_id = p.overture_id
left join registry_gone as g on g.overture_id = p.overture_id
order by st_hilbert(
    coalesce(o.longitude, p.registry_longitude, 0), coalesce(o.latitude, p.registry_latitude, 0),
    {'min_x': 138.9, 'min_y': 24.0, 'max_x': 154.0, 'max_y': 36.0}::box_2d
)
