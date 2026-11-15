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
   has_closed_signal は閉店の手がかり。Overture が閉店（operating_status = permanently_closed）としているか、Web サイトの
   ドメインが引けないかトップページが 404・410 で（int_website_check の website_gone）、AllThePlaces の店とも対応が付かない。
   重複のまとめ先にしない判定（int_overture_duplicate）と除外の理由（int_overture_disposition）の両方がこの列を使う。
   重複をまとめた行（int_overture_duplicate）は、place と place_excluded で決める。 #}

with defunct as (
    select * from read_csv('reference/places/defunct_brands.csv', header = true, all_varchar = true)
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
        or (coalesce(w.website_gone, false)
            and not exists (select 1 from {{ ref('int_alltheplaces_match') }} as a where a.overture_id = o.id)) as has_closed_signal
from {{ ref('stg_overture') }} as o
left join {{ ref('int_website_check') }} as w on w.overture_id = o.id
where o.city_code is not null
