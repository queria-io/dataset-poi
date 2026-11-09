{# 1 行 1 店。保健所の台帳（食品の営業許可・届出と、理容所・美容所・クリーニング所・旅館）と公的な施設一覧
   （介護サービス事業所・学校・保育所・児童館・子育て施設・公共施設）を芯にして Overture の行を突き合わせた結果を、
   状態（status）ごとに持つ。台帳と一覧を合わせて「台帳」と書く。
   根拠（evidence）のある行を公開の place に、無い行を非公開の place_unverified に分ける。
   - confirmed: 有効な許可があり、Overture と対応が付いた。位置・Web サイトは Overture、名称・住所は台帳
   - registry_only: 有効な許可があり、Overture に無い。位置は台帳の座標
   - closed: 期限切れの許可にだけ対応が付いた Overture の行
   - official_store: 台帳と対応の付かない Overture の行のうち、AllThePlaces（各社の公式サイトの店舗検索）の店と
     対応の付いたもの
   - unverified: 台帳と対応の付かない Overture の行のうち、除外の理由が無く、AllThePlaces とも対応の付かないもの
     （int_overture_disposition）。除外した行は place_excluded にある
   registry_replaced は、同じ区画（建物名と号室か階まで同じ住所）に、後から別の店の新規の許可が出た台帳の店
   （int_registry_replaced）。閉店した見込みが高いので、台帳を根拠に数えない。
   non_restaurant_kind は、飲食店営業の許可を持つが客が食事に来る店ではないもの（karaoke / facility_canteen）。
   カラオケは産業分類を 80（娯楽）に、施設の中の食堂は産業分類を NULL・分類を「その他」にする。
   registry_stale は、Overture と対応の付かない台帳の店（registry_only）のうち、台帳を根拠に数えないもの。理由は
   registry_stale_reason に持つ。台帳だけの飲食で許可日が var food_registry_only_max_years 年より前のもの
   （food_over_years）と、台帳に有効期限が無く（都の台帳、世田谷区・品川区）、許可日（新規・更新・確認日）が
   var registry_only_max_years 年より前か無いもの（no_expiry_over_years）。年数は抜き取りの営業の割合で決める。
   都の食品の台帳の「更新」の許可（古い制度の許可）を持つ店は、許可日が当初の許可日で古いので、
   var old_system_permit_valid_until（2029-05-31）までは年数で外さない。台帳に残っていても閉店していることが多い
   （多摩の抜き取りで、registry_only のうち営業を確かめられたのは 2 割に満たなかった）ので、台帳を根拠に数えない。
   evidence は place に載せる根拠の種類（macros/category_group.sql の evidence_types）。registry（食品・環境衛生の台帳）/
   public_facility_list（公的な施設一覧）/ official_store_list（AllThePlaces）。publish_basis はその先頭で、NULL の行
   （unverified）は公開しない。Web サイトの生死と Overture の確からしさは、根拠ではなく列として持つ。
   confirmed には、電話番号・名称・ローマ字で対応の付かなかった店を AI の判定で Overture に当てたもの
   （match_rule = ai）も入る。営業中とみなすのは confirmed・registry_only・official_store（is_open が真）。closed は偽、unverified は
   決まらないので NULL。
   状態とは別に、閉店の手がかりを closure_signal に持つ。手がかりが立っても状態は変えない。
   - overture_dropped: 店と同じ店に見える Overture の点が、前のリリースにあって最新のリリースから消えた
   - website_not_found: Overture の Web サイトが 404 / 410 か、ドメインが引けない（載せ先のページは見ない）
   - registry_dropped: 前のビルドで対応していた台帳の店が、今の台帳に無いか有効でなくなった
   industry_code は台帳の業種から決めた産業分類の中分類（int_registry_establishment）。台帳から決まらなければ Overture の分類。
   category_group は industry_code から決めた利用者向けの分類（macros/category_group.sql）。
   duplicate_count は、この行にまとめた Overture の重複の行の数（place_excluded の duplicate）。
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

unverified_row as (
    select d.overture_id, 'unverified' as status
    from {{ ref('int_overture_disposition') }} as d
    where d.exclude_reason is null
),

duplicate as (
    select duplicate_of as poi_id, count(*) as duplicate_count
    from {{ ref('int_overture_disposition') }}
    where exclude_reason = 'duplicate'
    group by all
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
        x.registry_kinds,
        x.industry_code as registry_industry_code,
        x.application_types,
        x.opened_on,
        x.opened_on_basis,
        x.building,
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
    case when p.status = 'unverified' and a.alltheplaces_id is not null then 'official_store' else p.status end as status,
    {#- registry_only を台帳の根拠に数えない理由。上から順に当てはめる
        - food_over_years: 台帳だけの飲食（産業分類 76・77）で、許可日が var('food_registry_only_max_years') 年より前
        - no_expiry_over_years: 台帳に有効期限が無く、許可日が var('registry_only_max_years') 年より前か無い -#}
    {%- set stale_reason %}
        case
            -- 古い制度の許可（都の食品の台帳の「更新」）は、有効なあいだは許可日が古くても数える
            when coalesce(p.application_types, '') like '%更新%'
                and current_date <= date '{{ var("old_system_permit_valid_until") }}' then null
            when p.status = 'registry_only'
                and (p.registry_kinds like '%food%' or p.registry_kinds like '%sanitation%')
                and p.registry_industry_code in ('76', '77')
                and p.permit_date_latest < current_date - interval {{ var('food_registry_only_max_years') }} year
                then 'food_over_years'
            when p.status = 'registry_only'
                and (p.registry_kinds like '%food%' or p.registry_kinds like '%sanitation%')
                and p.permit_expire_date is null
                and (p.permit_date_latest is null
                    or p.permit_date_latest < current_date - interval {{ var('registry_only_max_years') }} year)
                then 'no_expiry_over_years'
        end
    {%- endset %}
    {%- set registry_stale %}({{ stale_reason }}) is not null{% endset %}
    {%- set evidence %}
    list_filter([
        case when (p.registry_kinds like '%food%' or p.registry_kinds like '%sanitation%') and not {{ registry_stale }}
            and (rr.establishment_id is null or p.status = 'closed')
            then 'registry' end,
        case when p.registry_kinds like '%facility_list%' then 'public_facility_list' end,
        case when a.alltheplaces_id is not null then 'official_store_list' end
    ], x -> x is not null)
    {%- endset %}
    {{ evidence }} as evidence,
    {{ evidence }}[1] as publish_basis,
    {{ registry_stale }} as registry_stale,
    {{ stale_reason }} as registry_stale_reason,
    rr.establishment_id is not null and p.status <> 'closed' as registry_replaced,
    rr.replaced_on as registry_replaced_on,
    -- 台帳で決まらない unverified は、営業中とも閉店とも言わずに NULL にする
    case
        when p.status = 'closed' then false
        when len({{ evidence }}) > 0 then true
    end as is_open,
    coalesce(p.city_code, o.city_code) as city_code,
    {{ local_government_code('coalesce(p.city_code, o.city_code)') }} as local_government_code,
    coalesce(p.name, o.name_ja, o.name) as name,
    coalesce(p.name_romaji, o.name_romaji) as name_romaji,
    coalesce(p.address, o.address) as address,
    p.building,
    -- confirmed は Overture の位置を採る。台帳の座標は住所から求めたもので、町字の代表点までのものがある
    coalesce(o.latitude, p.registry_latitude) as latitude,
    coalesce(o.longitude, p.registry_longitude) as longitude,
    case when o.id is not null then 'overture' when p.registry_latitude is not null then 'registry' end as location_source,
    coalesce(p.phone, split_part(o.phones, ' ', 1)) as phone,
    o.websites,
    o.basic_category,
    {#- 飲食店営業の許可を持つが、客が食事に来る店ではないもの。カラオケは娯楽業（80）、施設の中の食堂は
        産業分類を決めずに分類を「その他」にする -#}
    {%- set base_industry = "coalesce(p.registry_industry_code, o.industry_code)" %}
    {%- set non_restaurant %}
        case
            when {{ base_industry }} in ('76', '77')
                and (coalesce(p.name, o.name_ja, o.name) like '%カラオケ%'
                    or coalesce(o.basic_category, '') in ('karaoke', 'music_venue')) then 'karaoke'
            when {{ base_industry }} in ('76', '77')
                and regexp_matches(
                    coalesce(p.name, o.name_ja, o.name),
                    '障害福祉|作業所|就労|社員食堂|職員食堂|学生食堂|事業所$|事業所[　 ]|大学|研究所|病院|老人ホーム|特別支援学校'
                ) then 'facility_canteen'
        end
    {%- endset %}
    {{ non_restaurant }} as non_restaurant_kind,
    case {{ non_restaurant }} when 'karaoke' then '80' when 'facility_canteen' then null else {{ base_industry }} end
        as industry_code,
    case
        when {{ non_restaurant }} is not null then 'rule'
        when p.registry_industry_code is not null then 'registry'
        when o.industry_code is not null then 'overture'
    end as industry_code_source,
    case {{ non_restaurant }}
        when 'karaoke' then '娯楽'
        when 'facility_canteen' then 'その他'
        else {{ category_group(base_industry, 'o.basic_category', 'p.business_types') }}
    end as category_group,
    o.industry_code as overture_industry_code,
    p.registry_kinds,
    p.business_types,
    p.application_types as permit_application_types,
    p.opened_on,
    p.opened_on_basis,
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
    coalesce(dc.duplicate_count, 0) as duplicate_count,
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
left join duplicate as dc on dc.poi_id = p.poi_id
left join {{ ref('int_registry_replaced') }} as rr on md5('registry:' || rr.establishment_id) = p.poi_id
order by st_hilbert(
    coalesce(o.longitude, p.registry_longitude, 0), coalesce(o.latitude, p.registry_latitude, 0),
    {'min_x': 138.9, 'min_y': 24.0, 'max_x': 154.0, 'max_y': 36.0}::box_2d
)
