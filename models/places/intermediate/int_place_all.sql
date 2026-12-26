{# 1 行 1 店。保健所の台帳（食品の営業許可・届出と、理容所・美容所・クリーニング所・旅館）と公的な施設一覧
   （介護サービス事業所・学校・保育所・児童館・子育て施設・公共施設）を芯にして Overture の行を突き合わせた結果を、
   状態（status）ごとに持つ。台帳と一覧を合わせて「台帳」と書く。
   根拠（evidence）のある行を公開の places に、無い行（registry_replaced の台帳の店）を非公開の unverified_places に分ける。
   - confirmed: 有効な許可があり、Overture と対応が付いた。位置・Web サイトは Overture、名称・住所は台帳。
     台帳の一覧が作られた後に期限が来た許可（int_registry_establishment の is_expired_after_list）だけの店も、Overture と
     対応が付いて、Overture の行に閉店の手がかり（int_overture_store の has_closed_signal・not_in_official_list）が無ければ入れる。
     一覧が古いだけで、許可を更新したかどうかは分からないため
   - registry_only: 有効な許可があり、Overture に無い。位置は台帳の座標
   - closed: 期限切れの許可にだけ対応が付いた Overture の行（上の confirmed に入るものを除く）
   - official_store: 台帳と対応の付かない Overture の行のうち、AllThePlaces（各社の公式サイトの店舗検索）の店と
     対応の付いたもの（int_alltheplaces_match）と、Overture の行とも台帳・一覧の店とも対応の付かない AllThePlaces の店
     （int_alltheplaces_only。位置・名称・分類は AllThePlaces）。台帳・一覧の店と対応の付いた AllThePlaces の店
     （int_alltheplaces_registry）は、その店の official_store_list の根拠になる
   - map_only: 台帳と対応の付かない Overture の行のうち、除外の理由が無く、AllThePlaces とも対応の付かないもの
     （int_overture_disposition）。根拠は地図データ（map_data）だけ。除外した行は excluded_places にある
   registry_replaced は、同じ区画（建物名と号室か階まで同じ住所）に、後から別の店の新規の許可が出た台帳の店
   （int_registry_replaced）。閉店した見込みが高いので、台帳を根拠に数えない。
   non_restaurant_kind は、飲食店営業の許可を持つが客が食事に来る店ではないもの（karaoke / facility_canteen / food_truck）。
   カラオケは産業分類を 80（娯楽）に、施設の中の食堂は産業分類を NULL・分類を「その他」にする。
   名称がドラッグストアのチェーンで、台帳の食肉・乳類の販売業の届出から 58 になった店は 60 にする（industry_code_source は rule）。
   名称がコンビニのチェーンで、台帳の飲食店営業の許可から 76・77 になった店は 58 にする（同じく rule）。
   台帳の許可日・確認日からの年数は、公開から外す理由に使わない。台帳は廃業・廃止の届けが出れば行が消え、
   長く続く店ほど日付が古い（環境衛生の台帳には更新の制度が無く、都の食品の台帳の「更新」の行は当初の許可日）。
   年数は permit_age_years に持ち、古い店の営業の割合は抜き取りで後から確かめる。
   evidence は places に載せる根拠の種類（macros/category_group.sql の evidence_types）。registry（食品・環境衛生の台帳）/
   public_facility_list（公的な施設一覧）/ official_store_list（AllThePlaces）/ map_data（台帳の無い Overture の行）。
   publish_basis はその先頭で、NULL の行（registry_replaced の台帳の店）は公開しない。
   Web サイトの生死と Overture の確からしさは、根拠ではなく列として持つ。
   営業中とみなすのは confirmed・registry_only・official_store（is_open が真）。closed は偽、map_only は
   地図データに載っているだけで営業が決まらないので NULL。
   状態とは別に、閉店の手がかりを closure_signal に持つ。手がかりが立っても状態は変えない。
   - overture_dropped: 店と同じ店に見える Overture の点が、前のリリースにあって最新のリリースから消えた
   - website_not_found: Overture の Web サイトが 404 / 410 か、ドメインが引けない（載せ先のページは見ない）
   - registry_dropped: 前のビルドで対応していた台帳の店が、今の台帳に無いか有効でなくなった
   - permit_closed: 食品衛生申請等システムに廃業の届出がある（int_registry_establishment の permit_closed_on）
   industry_code は産業分類の中分類。台帳・一覧の業種から決めたもの（int_registry_establishment）> 対応の付いた
   AllThePlaces の店の分類から決めたもの（reference/places/alltheplaces_category_industry.csv）> Overture の分類 の順に採る。
   category_group は industry_code から決めた利用者向けの分類（macros/category_group.sql）。
   duplicate_count は、この行にまとめた Overture の重複の行の数（excluded_places の duplicate）。
   範囲は範囲の都道府県のすべての区市町村。台帳の無い区市町村は、公的な施設一覧・公式の店舗一覧・地図データの行になる。 #}

with reg as (
    select * from {{ ref('int_registry_establishment') }}
),

ov as (
    select * from {{ ref('int_overture') }}
),

-- 電話番号・名称・ローマ字で付いた対応
match as (
    select * from {{ ref('int_registry_match') }}
),

-- AllThePlaces の分類から決める産業分類の中分類
alltheplaces_industry as (
    select * from read_csv('reference/places/alltheplaces_category_industry.csv', header = true, all_varchar = true)
),

-- まとめた店（同じ店の別の許可）の許可の数・業種・日付・出典を、取った店に足す
merged as (
    select
        m.merged_into as establishment_id,
        sum(r.permit_count)::bigint as permit_count,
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

expired_row as (
    select r.*, m.overture_id, m.match_rule, m.distance_m as match_distance_m,
        case when r.is_expired_after_list and not s.has_closed_signal and not s.not_in_official_list
            then 'confirmed' else 'closed' end as status,
        r.permit_count as total_permit_count, r.business_types as all_business_types,
        r.permit_date_latest as all_permit_date_latest, r.expire_date_latest as all_expire_date_latest,
        r.registry_sources as all_registry_sources, r.registry_license_ids as all_registry_license_ids
    from match as m
    join reg as r using (establishment_id)
    join {{ ref('int_overture_store') }} as s on s.overture_id = m.overture_id
    where m.role = 'expired'
),

map_only_row as (
    select d.overture_id, 'map_only' as status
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
      and s.poi_id not in (select md5('registry:' || establishment_id) from reg where is_valid or is_expired_after_list)
),

-- 区市町村ごとに、その区市町村を管轄する保健所の台帳として読んだ種類。台帳の無い区市町村では、飲食店などは
-- 地図データと公式の店舗一覧だけになる。
-- 取得元の名前に区市町村名（政令指定都市の区は市名）を含む台帳は、その区市町村の台帳とする。含まない台帳は都道府県の台帳で、
-- 保健所設置市・特別区（reference/places/health_center_cities.csv）の店は都道府県の保健所の管轄ではないので数えない。
-- 都道府県の台帳に保健所設置市の住所の店が数件混じっても、その市を「台帳あり」にしない
health_center_city as (
    select * from read_csv('reference/places/health_center_cities.csv', header = true, all_varchar = true)
),

city_registry as (
    select r.city_code, string_agg(distinct r.registry_kind, ', ' order by r.registry_kind) as city_registry_kinds
    from (
        select *, coalesce(nullif(regexp_extract(city_name, '^(.+?市).+区$', 1), ''), city_name) as jurisdiction_name
        from {{ ref('int_registry') }}
        -- 食品衛生申請等システムは電子申請の分だけで区市町村の店をすべては載せないので、台帳ありにしない
        where registry_kind <> 'facility_list' and registry_source <> 'mhlw' and city_code is not null
    ) as r
    where contains(r.source, r.jurisdiction_name)
       or not exists (
           select 1 from health_center_city as h where h.pref_code = r.pref_code and h.city = r.jurisdiction_name
       )
    group by r.city_code
),

-- 区市町村ごとに、食品の台帳として一番多くの行を読んだ一覧の時点（int_registry_permit の list_as_of、都の台帳は配布元の時点）
city_food_registry as (
    select city_code, arg_max_null(as_of, struct_pack(n := row_count, s := source)) as as_of
    from (
        select city_code, source, count(*) as row_count, max(coalesce(source_as_of, list_as_of)) as as_of
        from {{ ref('int_registry_permit') }}
        where registry_kind = 'food' and registry_source <> 'mhlw'
        group by city_code, source
    )
    group by city_code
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
        x.permit_closed_on,
        x.all_registry_sources as registry_sources,
        x.all_registry_license_ids as registry_license_ids,
        x.registry_kinds,
        x.industry_code as registry_industry_code,
        x.application_types,
        x.opened_on,
        x.opened_on_basis,
        x.building,
        x.list_source,
        x.list_code,
        x.legal_entity_number as registry_legal_entity_number,
        x.overture_id,
        x.match_rule,
        x.match_distance_m
    from (select * from registry_row union all by name select * from expired_row) as x
    union all by name
    select
        md5('overture:' || u.overture_id) as poi_id,
        u.status,
        u.overture_id
    from map_only_row as u
    union all by name
    -- Overture の行とも台帳・一覧の店とも対応の付かない公式の店舗一覧の店
    select
        md5('alltheplaces:' || x.alltheplaces_id) as poi_id,
        'official_store' as status,
        x.city_code,
        x.name,
        x.address,
        x.phone,
        x.lat as list_latitude,
        x.lon as list_longitude,
        x.website as list_website,
        x.industry_code as list_industry_code,
        x.alltheplaces_id as list_alltheplaces_id,
        x.alltheplaces_brand as list_alltheplaces_brand,
        x.alltheplaces_category as list_alltheplaces_category
    from {{ ref('int_alltheplaces_only') }} as x
)

select
    p.poi_id,
    case when p.status = 'map_only' and a.alltheplaces_id is not null then 'official_store' else p.status end as status,
    {%- set evidence %}
    list_filter([
        case when (p.registry_kinds like '%food%' or p.registry_kinds like '%sanitation%')
            and (rr.establishment_id is null or p.status = 'closed')
            then 'registry' end,
        case when p.registry_kinds like '%facility_list%' then 'public_facility_list' end,
        case when coalesce(a.alltheplaces_id, ar.alltheplaces_id, p.list_alltheplaces_id) is not null
            then 'official_store_list' end,
        case when p.registry_kinds is null and p.overture_id is not null then 'map_data' end
    ], lambda x: x is not null)
    {%- endset %}
    {{ evidence }} as evidence,
    {{ evidence }}[1] as publish_basis,
    -- 台帳の最新の許可日・確認日からの年数。都の食品の台帳の「更新」の行は当初の許可日なので、実際の更新より古く出る
    date_diff('year', p.permit_date_latest, current_date) as permit_age_years,
    rr.establishment_id is not null and p.status <> 'closed' as registry_replaced,
    rr.replaced_on as registry_replaced_on,
    -- 地図データだけが根拠の map_only は、営業中とも閉店とも言わずに NULL にする
    case
        when p.status = 'closed' then false
        when len(list_filter({{ evidence }}, lambda x: x <> 'map_data')) > 0 then true
    end as is_open,
    coalesce(p.city_code, o.city_code) as city_code,
    {{ local_government_code('coalesce(p.city_code, o.city_code)') }} as local_government_code,
    cr.city_registry_kinds,
    case when contains(cr.city_registry_kinds, 'food') then cf.as_of end as city_food_registry_as_of_date,
    -- 公式の店舗一覧と対応した Overture の行は、一覧のブランドと支店名を名称にする（Overture の名称は「ワークマン」など
    -- ブランドだけのことがある）
    coalesce(
        p.name,
        case when atp.brand is not null and atp.branch is not null then atp.brand || ' ' || atp.branch end,
        o.name_ja,
        o.name
    ) as name,
    coalesce(p.name_romaji, o.name_romaji) as name_romaji,
    coalesce(p.address, o.address) as address,
    p.building,
    -- confirmed は Overture の位置を採る。台帳の座標は住所から求めたもので、町字の代表点までのものがある
    -- 位置は Overture > 台帳 > 公式の店舗一覧 の順に採る。公式の店舗一覧の位置は地図の中心などでずれることがある
    coalesce(o.latitude, p.registry_latitude, p.list_latitude) as latitude,
    coalesce(o.longitude, p.registry_longitude, p.list_longitude) as longitude,
    case
        when o.id is not null then 'overture'
        when p.registry_latitude is not null then 'registry'
        when p.list_latitude is not null then 'alltheplaces'
    end as location_source,
    coalesce(p.phone, split_part(o.phones, ' ', 1)) as phone,
    coalesce(o.websites, p.list_website) as websites,
    o.basic_category,
    {#- 飲食店営業の許可を持つが、客が食事に来る店ではないもの。カラオケは娯楽業（80）、施設の中の食堂は
        産業分類を決めずに分類を「その他」にする -#}
    {#- 食品の許可は「その住所に飲食・食品の営業がある」ことを示すだけで、施設の主な用途は示さない。Overture が
        宿泊施設・学校・病院・博物館・競技場・役所・寺社などとする行は、食品の許可の業種で上書きしない。
        カテゴリは施設の種類がはっきりしたものだけにする（gaming_venue・arts_and_entertainment・wellness_service などは
        飲食店が入っていることが多く、入れない） -#}
    {%- set facility_industry %}
        case
            when p.registry_industry_code in ('09', '58', '76', '77')
                and o.basic_category in (
                    'hotel', 'resort', 'lodging', 'inn', 'bed_and_breakfast', 'private_lodging', 'campground',
                    'elementary_school', 'middle_school', 'high_school', 'college_university', 'campus_building', 'preschool',
                    'hospital', 'senior_living_facility',
                    'museum', 'art_museum', 'history_museum', 'science_museum', 'aquarium', 'zoo', 'planetarium', 'library',
                    'stadium_arena', 'golf_course', 'swimming_pool', 'amusement_park', 'movie_theater', 'theatre_venue',
                    'government_office', 'police_station', 'fire_station', 'military_base', 'courthouse',
                    'place_of_worship', 'buddhist_place_of_worship', 'christian_place_of_worship', 'shinto_shrine',
                    'religious_landmark'
                )
                then o.industry_code
        end
    {%- endset %}
    {%- set place_name = "coalesce(p.name, o.name_ja, o.name, '')" %}
    {%- set base_industry = "coalesce(" ~ facility_industry ~ ", p.registry_industry_code, atp_i.industry_code, p.list_industry_code, o.industry_code)" %}
    {#- 学校・保育所・介護施設・工場などの給食室と食堂。「○○小学校前店」「元○○小学校」「○○保育園カフェ」のように、
        施設の名前を店の名前に使う店は除く。給食の受託会社の「○○保育園店」「○○号店（○○保育園）」は給食室 -#}
    {%- set school_or_care_kitchen %}
        (regexp_matches({{ place_name }}, '(小学校|中学校|保育園|保育所|幼稚園|こども園)(営業)?店$|店[（(][^）)]*(小学校|中学校|保育園|保育所|幼稚園|こども園|給食)')
            or (regexp_matches(
                    {{ place_name }},
                    '保育園|保育所|保育室|こども園|子ども園|幼稚園|小学校|中学校|高等学校|高校($|[ 　]|食堂|校内|学食)|従業員食堂|社食($|[ 　（(）)])|給食(室|センター|部|場|調理|棟|施設|共同)|介護老人|老人保健|老健|特別養護|特養|デイサービス|グループホーム|ケアホーム|学生寮|社員寮|独身寮|女子寮|男子寮|工場内?食堂'
                )
                and not regexp_matches({{ place_name }}, '店$|店[（(]|旧|元|跡|廃校|前|カフェ|CAFE|[Cc]afe|喫茶|レストラン|居酒屋|スナック|自動車学校')))
    {%- endset %}
    {#- 車で営業する店。営業車のナンバー（「富山800す1234」）を名前に書く台帳がある -#}
    {%- set food_truck %}
        regexp_matches(
            {{ place_name }},
            'キッチンカー|キッチントラック|移動販売|フードトラック|[0-9０-９]+ ?号車|(^|[^A-Za-z])([Kk]itchen|KITCHEN) ?([Cc]ar|CAR)($|[^A-Za-z])|[一-龠ぁ-んァ-ヶ] ?[0-9０-９]{2,3} ?[ぁ-ん] ?[0-9０-９・･.．-]{1,5}[ 　]*[)）]?$'
        )
    {%- endset %}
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
            when {{ base_industry }} in ('76', '77') and {{ school_or_care_kitchen }} then 'facility_canteen'
            when {{ base_industry }} in ('76', '77') and {{ food_truck }} then 'food_truck'
        end
    {%- endset %}
    {{ non_restaurant }} as non_restaurant_kind,
    {#- ドラッグストアは食品の台帳に食肉・乳類の販売業の届出を出すので、台帳の業種からは 58 になる。
        名称がドラッグストアのチェーンなら 60（その他の小売業）にする -#}
    {%- set drugstore %}
        ({{ base_industry }} = '58' and regexp_matches(
            coalesce(p.name, o.name_ja, o.name, ''),
            'ドラッグ|マツモトキヨシ|マツキヨ|ウエルシア|ツルハ|スギ薬局|サンドラッグ|ココカラファイン|コスモス薬品|クリエイト|カワチ薬品|セイムス|キリン堂|トモズ|クスリのアオキ|ゲンキー|サツドラ'
        ))
    {%- endset %}
    {#- コンビニは店内調理のために飲食店営業の許可を取るので、台帳の業種からは 76 になることがある。
        名称がコンビニのチェーンなら 58（飲食料品小売業）にする -#}
    {%- set convenience %}
        ({{ base_industry }} in ('76', '77') and regexp_matches(
            coalesce(p.name, o.name_ja, o.name, ''),
            'セブン.?イレブン|ファミリーマート|ファミマ|ローソン|ミニストップ|デイリーヤマザキ|ヤマザキデイリー|セイコーマート|ニューデイズ|ニューディズ|NewDays'
        ))
    {%- endset %}
    {#- 持ち帰り弁当・宅配ピザ・仕出しの店は食品の台帳では「飲食店営業」で、AllThePlaces・Overture でも
        fast_food・restaurant なので 76 になる。名称が持ち帰り・配達のチェーンか、業態を書いた名称なら 77 にする -#}
    {%- set takeout %}
        ({{ base_industry }} = '76' and regexp_matches(
            coalesce(p.name, o.name_ja, o.name, '') || ' ' || coalesce(atp.brand, ''),
            'ほっともっと|ほっかほっか亭|オリジン弁当|キッチンオリジン|かまどや|銀のさら|釜寅|小僧寿し|京樽|ドミノ|ピザーラ|ピザハット|ナポリの窯|ストロベリーコーンズ|ロイヤルハット|テンフォー|ピザポケット|ワタミの宅食|配食のふれあい|まごころ弁当|弁当|べんとう|仕出し|デリバリー|ケータリング|テイクアウト|持ち帰り|配食|宅配'
        ))
    {%- endset %}
    case
        when {{ non_restaurant }} = 'karaoke' then '80'
        when {{ non_restaurant }} in ('facility_canteen', 'food_truck') then null
        when {{ drugstore }} then '60'
        when {{ convenience }} then '58'
        when {{ takeout }} then '77'
        else {{ base_industry }}
    end as industry_code,
    case
        when {{ non_restaurant }} is not null or {{ drugstore }} or {{ convenience }} or {{ takeout }} then 'rule'
        when {{ facility_industry }} is not null then 'overture'
        when p.registry_industry_code is not null then 'registry'
        when coalesce(atp_i.industry_code, p.list_industry_code) is not null then 'alltheplaces'
        when o.industry_code is not null then 'overture'
    end as industry_code_source,
    {%- set final_group %}
        case
            when {{ non_restaurant }} = 'karaoke' then '娯楽'
            when {{ non_restaurant }} in ('facility_canteen', 'food_truck') then 'その他'
            when {{ drugstore }} then 'その他小売'
            when {{ convenience }} then '食料品小売'
            when {{ takeout }} then '飲食'
            else {{ category_group(base_industry, 'o.basic_category', 'p.business_types') }}
        end
    {%- endset %}
    {{ final_group }} as category_group,
    o.industry_code as overture_industry_code,
    p.registry_kinds,
    p.business_types,
    p.application_types as permit_application_types,
    p.opened_on,
    p.opened_on_basis,
    p.permit_count,
    p.permit_date_latest,
    p.permit_expire_date,
    p.permit_closed_on,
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
        case when g.overture_id is not null then 'registry_dropped' end,
        case when p.permit_closed_on is not null then 'permit_closed' end
    ), '') as closure_signal,
    coalesce(a.alltheplaces_id, ar.alltheplaces_id, p.list_alltheplaces_id) as alltheplaces_id,
    coalesce(a.alltheplaces_brand, ar.alltheplaces_brand, p.list_alltheplaces_brand) as alltheplaces_brand,
    coalesce(atp_r.category_key || '=' || atp_r.category, p.list_alltheplaces_category) as alltheplaces_category,
    atp_h.opening_hours,
    atp_h.brand_wikidata,
    coalesce(bo.corporate_number, p.registry_legal_entity_number) as operator_corporate_number,
    case when bo.corporate_number is not null then 'brand'
        when p.registry_legal_entity_number is not null then 'registry' end as operator_legal_entity_source,
    bo.operator_wikidata,
    p.list_source,
    p.list_code,
    coalesce(dc.duplicate_count, 0) as duplicate_count,
    p.match_rule,
    round(p.match_distance_m, 1) as match_distance_m,
    st_point(
        coalesce(o.longitude, p.registry_longitude, p.list_longitude), coalesce(o.latitude, p.registry_latitude, p.list_latitude)
    ) as geometry
from place as p
left join ov as o on o.id = p.overture_id
left join {{ ref('int_alltheplaces_match') }} as a on a.overture_id = p.overture_id
left join {{ ref('int_alltheplaces') }} as atp on atp.place_id = a.alltheplaces_id
left join (
    select * from {{ ref('int_alltheplaces_registry') }}
    qualify row_number() over (partition by poi_id order by distance_m, alltheplaces_id) = 1
) as ar on ar.poi_id = p.poi_id
left join (
    select poi_id, max(release) as last_seen_release from {{ ref('int_overture_dropped') }} group by poi_id
) as d on d.poi_id = p.poi_id
left join {{ ref('int_website_check') }} as w on w.overture_id = p.overture_id
left join registry_gone as g on g.overture_id = p.overture_id
left join duplicate as dc on dc.poi_id = p.poi_id
left join {{ ref('int_alltheplaces') }} as atp_r on atp_r.place_id = coalesce(a.alltheplaces_id, ar.alltheplaces_id)
left join {{ ref('int_alltheplaces') }} as atp_h
    on atp_h.place_id = coalesce(a.alltheplaces_id, ar.alltheplaces_id, p.list_alltheplaces_id)
left join {{ ref('stg_brand_operator') }} as bo on bo.brand_wikidata = atp_h.brand_wikidata
left join alltheplaces_industry as atp_i on atp_i.category = atp_r.category_key || '=' || atp_r.category
left join {{ ref('int_registry_replaced') }} as rr on md5('registry:' || rr.establishment_id) = p.poi_id
left join city_registry as cr on cr.city_code = coalesce(p.city_code, o.city_code)
left join city_food_registry as cf on cf.city_code = coalesce(p.city_code, o.city_code)
order by st_hilbert(
    coalesce(o.longitude, p.registry_longitude, p.list_longitude, 0), coalesce(o.latitude, p.registry_latitude, p.list_latitude, 0),
    {'min_x': 122.0, 'min_y': 20.0, 'max_x': 154.0, 'max_y': 46.0}::box_2d
)
