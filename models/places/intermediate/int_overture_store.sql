{# 範囲の都道府県の Overture の行に、店として載せない理由のうち、行だけで決まるもの（pre_exclude_reason）を付ける。
   1 行が Overture の行 1 つ。台帳の店と対応の付いた行もここに入る（その行は理由があっても台帳の店として載る）。
   理由は上から順に当てはめる。
   - unattended: 人のいない設備。産業分類の表で is_unattended のもの、ATM・駐車場、名前に ATM を含む点
     （int_overture_place で突き合わせの相手から外すものと同じ）と、名前に「証明写真」「スピード写真」を含む点
   - not_store: 店でない交通の施設。分類が駅（train_station）・バス停や駅の事務室（public_transit_facility_or_service）
     の点と、分類がラウンジ（lounge）で名前が待合所・会議室・空港やロビーのラウンジの点
   - defunct_brand: ブランドが無くなった店の名前の点（reference/places/defunct_brands.csv。ブランド・名前の頭の型・
     分類・ブランドの終わった日）
   - no_industry: 分類から産業分類の中分類が決まらない（川・橋・山などの地物や、分類の無い行）
   - out_of_city: 住所の区市町村と、位置の区市町村が食い違う。住所が日本語で区市町村名が読めるときだけ見る
   - duplicate: Overture のデータセットが重複とした行（overturemaps.places.place の exclude_reason = duplicate）
   - low_confidence: Overture のデータセットが確からしさが低いとした行（exclude_reason = low_confidence）
   has_closed_signal は閉店の手がかり。次のどれかに当たる。2 つ目と 3 つ目は、AllThePlaces の店と対応の付く行には当てない。
   - Overture が閉店（operating_status = permanently_closed）としている
   - Web サイトのドメインが引けないかトップページが 404・410（int_website_check の website_gone）
   - Overture が Foursquare から取り込んだ行で、同じ店とみなした Foursquare の行が閉店（date_closed がある）で、
     閉店でない行が無い。ほかの出典の行には Foursquare の閉店を当てない。同じ店とみなす条件は int_place_foursquare と同じ
   重複のまとめ先にしない判定（int_overture_duplicate）と除外の理由（int_overture_disposition）の両方がこの列を使う。
   not_in_official_list は、公式の店舗一覧が全店を載せているチェーン（reference/places/complete_chains.csv）の名前なのに、
   AllThePlaces のそのブランドの店と対応が付かず、300m 以内にそのブランドの店も無い行。閉店した店か、位置のずれた二重の点。
   都道府県ごとに、AllThePlaces のそのブランドの店が名前の当たる Overture の行の半分に満たないときは、一覧の取得が
   欠けたとみて当てはめない。has_closed_signal と同じく、重複のまとめ先にしない判定と除外の理由の両方が使う。
   重複をまとめた行（int_overture_duplicate）は、places と excluded_places で決める。
   alias_spider は、チェーンを略称の名前（「スタバ」「ファミマ」、reference/places/brand_alias.csv）で載せた行の、
   そのチェーンの AllThePlaces のスパイダー。int_overture_duplicate が近くの一覧の店にまとめる。 #}

with defunct as (
    select * from read_csv('reference/places/defunct_brands.csv', header = true, all_varchar = true)
),

chain as (
    select * from read_csv('reference/places/complete_chains.csv', header = true, all_varchar = true)
),

-- 全店の一覧があるチェーンの名前の行
chain_row as (
    select o.id as overture_id, o.pref_code, c.spider, c.brand, o.latitude, o.longitude
    from {{ ref('int_overture') }} as o
    join chain as c
        on regexp_matches(coalesce(o.name_norm, ''), c.name_pattern)
        and (c.exclude_pattern is null or not regexp_matches(o.name_norm, c.exclude_pattern))
    where o.city_code is not null
),

-- チェーンを略称の名前（「スタバ」「ファミマ」、reference/places/brand_alias.csv）で載せた行。除外せずに、
-- int_overture_duplicate が近くの一覧の店へまとめる
alias_row as (
    select o.id as overture_id, any_value(b.spider) as spider
    from {{ ref('int_overture') }} as o
    join read_csv('reference/places/brand_alias.csv', header = true, all_varchar = true) as b
        on regexp_matches(coalesce(o.name_norm, ''), b.alias_pattern)
        and (b.exclude_pattern is null or not regexp_matches(o.name_norm, b.exclude_pattern))
    where o.city_code is not null
    group by o.id
),

chain_atp as (
    select a.pref_code, a.spider, a.brand, a.lat, a.lon,
        floor(a.lat / 0.002)::int as cell_y, floor(a.lon / 0.0025)::int as cell_x
    from {{ ref('int_alltheplaces') }} as a
    join chain as c using (spider, brand)
),

-- 一覧が欠けずに取れている都道府県とブランド
chain_complete as (
    select r.pref_code, r.spider, r.brand
    from chain_row as r
    left join (select pref_code, spider, brand, count(*) as n from chain_atp group by all) as a using (pref_code, spider, brand)
    group by all
    having coalesce(any_value(a.n), 0) >= 0.5 * count(*)
),

chain_row_cell as (
    select r.overture_id, floor(r.latitude / 0.002)::int + dy as cell_y, floor(r.longitude / 0.0025)::int + dx as cell_x
    -- 300m まで拾うので、隣の 2 つ先のセルまで見る（1 セルは約 220m）
    from chain_row as r, range(-2, 3) as y(dy), range(-2, 3) as x(dx)
),

-- 300m 以内に同じブランドの店がある行
chain_near as (
    select distinct r.overture_id
    from chain_row_cell as c
    join chain_row as r using (overture_id)
    join chain_atp as a
        on a.spider = r.spider and a.brand = r.brand and a.cell_y = c.cell_y and a.cell_x = c.cell_x
    where {{ distance_m('a.lat', 'a.lon', 'r.latitude', 'r.longitude') }} <= 300
),

not_in_list as (
    select distinct r.overture_id
    from chain_row as r
    join chain_complete using (pref_code, spider, brand)
    where r.overture_id not in (select overture_id from {{ ref('int_alltheplaces_match') }})
        and r.overture_id not in (select overture_id from chain_near)
),

foursquare_row as (
    select id as overture_id, coalesce(name_ja, name) as name, latitude, longitude,
        {{ phone_digits("split_part(phones, ' ', 1)") }} as phone_key
    from {{ ref('int_overture') }}
    where list_contains(string_split(source_datasets, ', '), 'Foursquare')
),

foursquare as (
    select name, latitude, longitude, date_closed, {{ phone_digits('tel') }} as phone_key
    from {{ ref('stg_foursquare') }}
),

foursquare_pair as (
    select r.overture_id, f.date_closed
    from foursquare_row as r
    join foursquare as f on f.phone_key = r.phone_key
    where length(r.phone_key) between 10 and 11 and r.phone_key like '0%'
        and {{ distance_m('r.latitude', 'r.longitude', 'f.latitude', 'f.longitude') }} <= 500
    union all
    select r.overture_id, f.date_closed
    from foursquare_row as r
    join foursquare as f on f.name = r.name
    where {{ distance_m('r.latitude', 'r.longitude', 'f.latitude', 'f.longitude') }} <= 100
),

foursquare_closed as (
    select overture_id
    from foursquare_pair
    group by overture_id
    having bool_and(date_closed is not null)
)

select
    o.id as overture_id,
    o.city_code,
    o.address_city_code,
    o.industry_code,
    {{ category_group('o.industry_code', 'o.basic_category', 'null') }} as category_group,
    o.confidence,
    o.exclude_reason as overture_exclude_reason,
    o.duplicate_of as overture_duplicate_of,
    case
        when o.is_unattended
            or coalesce(o.basic_category, '') in ('atm', 'parking')
            or regexp_matches(coalesce(o.alt_name_norm, ''), '(^|[^a-z])atm([^a-z]|$)|共同出張所|イーネット')
            or regexp_matches(coalesce(o.name, ''), '証明写真|スピード写真')
            then 'unattended'
        when coalesce(o.basic_category, '') in ('train_station', 'public_transit_facility_or_service')
            or (o.basic_category = 'lounge'
                and regexp_matches(coalesce(o.name, ''), '待合|会議室|(空港|エアポート|ロビー|インターネット)ラウンジ'))
            then 'not_store'
        when exists (
            select 1 from defunct as d
            where d.basic_category = o.basic_category and regexp_matches(coalesce(o.name_norm, ''), d.name_pattern)
        ) then 'defunct_brand'
        when o.industry_code is null then 'no_industry'
        when o.address_city_code is not null and o.address_city_code <> o.city_code then 'out_of_city'
        when o.exclude_reason = 'duplicate' then 'duplicate'
        when o.exclude_reason = 'low_confidence' then 'low_confidence'
    end as pre_exclude_reason,
    coalesce(o.operating_status = 'permanently_closed', false)
        or ((coalesce(w.website_gone, false) or fc.overture_id is not null)
            and not exists (select 1 from {{ ref('int_alltheplaces_match') }} as a where a.overture_id = o.id)) as has_closed_signal,
    n.overture_id is not null as not_in_official_list,
    ar.spider as alias_spider
from {{ ref('int_overture') }} as o
left join {{ ref('int_website_check') }} as w on w.overture_id = o.id
left join not_in_list as n on n.overture_id = o.id
left join alias_row as ar on ar.overture_id = o.id
left join foursquare_closed as fc on fc.overture_id = o.id
where o.city_code is not null
