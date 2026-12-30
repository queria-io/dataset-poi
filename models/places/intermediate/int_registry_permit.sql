{# 台帳の許可・届出の 1 件ごとに、どの店にまとめるか（establishment_id）と、店の許可か・有効か・産業分類を付ける。
   is_store は店（客が来る場所）の許可・届出。次のものを残す。
   - 食品: 飲食店営業（旧法の喫茶店営業を含む）と、店で売る販売業（コンビニ・百貨店とスーパー・食肉・魚介類・
     乳類・野菜果物・弁当・米穀類・その他の食料・飲料販売業）と菓子製造業（パン屋・菓子屋の製造小売）。
     集団給食・自動車（キッチンカー）・露店・屋台・仮設・臨時の営業・自動販売機・行商・菓子以外の製造業は除く。
     業種に自動車や露店と書かない台帳でも、住所に番地ではなく営業する区域（「市内一円」「県内全域」「保健所管内」）を
     書いた許可は、決まった場所の無い営業なので除く（no_fixed_place）
   - 環境衛生: 理容所・美容所・クリーニング所・旅館。店を持たないクリーニングの無店舗取次店は除く
   - 公的な施設一覧（registry_kind = facility_list）: 介護サービス事業所・障害福祉サービス等事業所・学校・医療機関・福祉施設・
     保育所・児童館・子育て施設・公共施設。
     食品と環境衛生の台帳の無い区市町村の行も残す
   業種は自治体ごとに書き方が違うので、standard_business_type でそろえた bt で判定する（business_type は台帳のまま）。
   is_out_of_scope は店舗データの範囲の外の施設。区市町村の公共施設一覧にある土地（用地・市有地・敷地・進入路・
   防火水槽）、公園・緑地・広場・児童遊園、駐車場・駐輪場・車庫・倉庫・トイレ・置場と、もう使っていない施設（名前が
   「旧」で始まる）。is_store にせず、excluded_places に out_of_scope で残す
   is_not_public は一般の客が入れない食品の台帳の店。業種から見て店になる許可のうち、名称に「社員」「職員」「社内」
   「統括センター」を含むものと、「事業所」を含み「福祉」「支援」「介護」「障害」「就労」「ホーム」「保育」を含まない
   もの（会社の中の売店・食堂）。福祉の事業所のパン・弁当の部門は一般の客に売るので残す。is_store にせず、excluded_places に not_public で残す
   is_food_service は is_store のうち飲食店営業・喫茶店営業のもの。
   permit_industry_code は業種から決めた日本標準産業分類の中分類（2 桁）。業種から決められないもの
   （包装した食品だけを売る販売業）は NULL。
   - 75 宿泊業: 旅館
   - 78 洗濯・理容・美容・浴場業: 理容所・美容所・クリーニング所
   - 77 持ち帰り・配達飲食サービス業: 飲食店営業の弁当屋・仕出し屋
   - 58 飲食料品小売業: 飲食店営業のそうざい店・コンビニエンスストア等、コンビニ、百貨店・総合スーパー、食料品の販売業、
     菓子製造業。百貨店・総合スーパーの届出は食品スーパーにも出ているので、各種商品小売業（56）ではなく 58 にする
   - 76 飲食店: それ以外の飲食店営業と喫茶店営業
   - 81 学校教育: 学校と、子育て施設のうち幼稚園
   - 85 社会保険・社会福祉・介護事業: 介護サービス事業所、障害福祉サービス等事業所、福祉施設、保育所・児童館・子育て施設（幼稚園を除く）
   - 83 医療業: 医療情報ネットと国土数値情報の病院・診療所・歯科診療所・助産所
   - 60 その他の小売業: 医療情報ネットの薬局（医薬品小売）
   - 公共施設は施設の種類が一覧に無いので NULL
   is_retail_chain はコンビニと百貨店・総合スーパーの届出。中で調理して飲食店営業の許可も持つ店を、飲食店ではなく
   食料品小売にするのに使う（int_registry_establishment）。
   is_expired_after_list は、自治体の一覧（japan_facilities）が作られた後に期限が来た許可。一覧は作られた時点で有効な許可だけを
   載せるので、一覧が古いと、更新して営業している店の許可も期限切れに見える（令和 3 年 3 月末時点の京都市の一覧など）。
   一覧の時点（list_as_of）は、一覧の名前に年月日があればその日、無ければ一覧の中で最も新しい許可日にする。
   許可日の無い一覧は、最も早い有効期限にする（1 件だけ飛び離れて古い期限があるので、下から 0.1% の値を採る）。
   has_closed_dates は、廃業日を載せている一覧（渋谷区など）の行。廃業日の無い行は、期限が切れるまで営業しているとみなせる。
   有効期限の列が無い台帳（世田谷区・品川区・多摩・環境衛生）は、載っている許可を有効とみなす。
   同じ区市町村で、名称（name_norm）と住所（町名と番地）が同じ許可を 1 店とする。
   公的な施設一覧は、同じ施設が別の一覧に名前の書き方を変えて載る（「日野市立日野第一小学校」と「日野第一小学校」）。
   同じ区市町村の別の一覧の行で 150m 以内にあり、名称が同じもの（一覧の種類を問わない。公共施設一覧には学校・保育所も
   載る）と、同じ list_group で名称の一方が他方を含むものは、一覧の優先順（国・都の一覧 > 区市町村の一覧）で先の行と
   同じ店にする。
   食品の台帳にも、同じ施設の売店・部門ごとに許可が出ている（動物園の売店、庭園の売店、作業所のパン部門と弁当部門）。
   同じ区市町村で、電話番号と住所（町名と番地）が同じで、名称の頭の 4 文字以上が同じ店は、名称の短い方の店にまとめる。
   食品衛生申請等システム（registry_source = mhlw）の許可は、同じ区市町村・同じ町名で、名称か電話番号が同じで名称の頭の
   4 文字以上が同じ自治体の台帳の店があれば、番地の一方が他方の頭と同じとき（「渋谷:2」と「渋谷:2-19-15」）その店にまとめる。 #}

{%- set out_of_scope -%}
    coalesce(list_group in ('public', 'public_nlftp') and regexp_matches(
        name,
        '駐車場|駐輪場|車庫|倉庫|保管庫|トイレ|置場|用地|市有地|区有地|敷地|地内|進入路|水槽|火の見|公園|緑地|広場|児童遊園|緑道|^旧'
    ), false)
{%- endset %}

{%- set not_public -%}
    coalesce(registry_kind = 'food' and (
        regexp_matches(name, '社員|職員|社内|統括センター')
        or (regexp_matches(name, '事業所') and not regexp_matches(name, '福祉|支援|介護|障害|就労|ホーム|保育'))
    ), false)
{%- endset %}

{%- set no_fixed_place -%}
    coalesce(registry_kind = 'food' and regexp_matches(
        address, '^[^0-9０-９]*(一円|[都道府県市区町]内|管内|全域)([ 　（(、及]|$)'
    ), false)
{%- endset %}

{#- 業種から見て店になる許可。範囲の外と一般の客が入れないものを除く前の判定 -#}
{%- set store_rule -%}
    (case
        when {{ no_fixed_place }} then false
        when registry_kind = 'facility_list' then true
        when registry_kind = 'sanitation' then bt not like '%無店舗取次店%'
        when business_type is null then permit_type = '許可'
        when regexp_matches(bt, '自動車|露店|キッチンカー|屋台|仮設|臨時|移動|営業車|販売車|給食|自動販売機') then false
        else bt like '飲食店営業%' or bt like '喫茶店営業%'
            or bt like 'コンビニエンスストア%' or bt like '百貨店、総合スーパー%'
            or bt like '食肉販売業%' or bt like '魚介類販売業%' or bt like '乳類販売業%'
            or bt like '野菜果物販売業%' or bt like '弁当販売業%' or bt like '米穀類販売業%'
            or bt like 'その他の食料・飲料販売業%' or bt like '菓子製造業%'
    end)
{%- endset %}

with permit as (
    select
        *,
        {{ standard_business_type('business_type') }} as bt,
        case when registry_source = 'japan_facilities' then coalesce(
            try_strptime(nullif(regexp_extract(source, '(20[0-9]{2}年[0-9]+月[0-9]+日)', 1), ''), '%Y年%m月%d日')::date,
            try_strptime(
                2018 + try_cast(nullif(regexp_extract(source, '令和([0-9]+)年[0-9]+月[0-9]+日', 1), '') as int)
                    || regexp_extract(source, '令和[0-9]+(年[0-9]+月[0-9]+日)', 1),
                '%Y年%m月%d日'
            )::date,
            max(permit_date) filter (where permit_date <= current_date) over (partition by source),
            quantile_disc(expire_date, 0.001) over (partition by source)
        ) end as list_as_of,
        bool_or(closed_date is not null) over (partition by source) as has_closed_dates
    from {{ ref('int_registry') }}
    where city_code is not null and name_norm is not null
),

typed as (
    select
        *,
        {{ out_of_scope }} as is_out_of_scope,
        {{ not_public }} and {{ store_rule }} as is_not_public,
        not {{ out_of_scope }} and not {{ not_public }} and {{ store_rule }} as is_store,
        case
            when list_group = 'school' or (list_group = 'childcare' and bt like '%幼稚園%') then '81'
            when list_group in ('care', 'childcare', 'disability', 'welfare') then '85'
            when list_group = 'medical' and bt like '%薬局%' then '60'
            when list_group in ('medical', 'medical_nlftp') then '83'
            when list_group = 'real_estate' then '68'
            when list_group in ('public', 'public_nlftp') then null
            when registry_kind = 'sanitation' and bt like '旅館%' then '75'
            when registry_kind = 'sanitation' then '78'
            when business_type is null then null
            when bt like '飲食店営業%' and (bt like '%弁当屋%' or bt like '%仕出し屋%') then '77'
            when bt like '飲食店営業%' and (bt like '%そうざい%' or bt like '%コンビニ%') then '58'
            when bt like '飲食店営業%' or bt like '喫茶店営業%' then '76'
            when bt like 'その他の食料・飲料販売業%' and bt not like '%(店舗)%' then null
            when bt like 'コンビニエンスストア%' or bt like '百貨店、総合スーパー%' or bt like '%販売業%'
                or bt like '菓子製造業%' then '58'
        end as permit_industry_code,
        registry_kind = 'food' and (bt like 'コンビニエンスストア%' or bt like '百貨店、総合スーパー%') as is_retail_chain
    from permit
),

{#- 同じ施設が複数の一覧に載るときに名称・住所・コードを採る順。コードを持つ国の一覧 > 都の一覧 > 区市町村の一覧 >
    コードの無い国土数値情報の一覧 -#}
{%- set list_rank = "case when source in ('国土数値情報 学校', '厚生労働省 介護サービス情報公表システム', '厚生労働省 医療情報ネット', '厚生労働省 障害福祉サービス等情報公表システム') then 1 when source = '東京都福祉局 社会福祉施設等一覧' then 2 when source like '国土数値情報%' then 4 else 3 end" %}

keyed as (
    select
        md5(concat_ws('|', city_code, name_norm, address_key)) as own_establishment_id,
        -- 同じ店にまとめた一覧の行のうち、名称・住所を採る行の順
        {{ list_rank }} as source_rank,
        *
    from (
        select
            *,
            registry_kind = 'food' and (bt like '飲食店営業%' or bt like '喫茶店営業%' or business_type is null)
                and is_store as is_food_service,
            expire_date is null or expire_date >= current_date as is_valid,
            coalesce(expire_date < current_date and expire_date >= list_as_of, false) as is_expired_after_list,
            coalesce(address_town || ':' || array_to_string(address_numbers, '-'), address, '') as address_key
        from typed
    )
),

-- 別の一覧に載る同じ施設。優先順で先の行の店にまとめる
list_row as (
    select own_establishment_id, city_code, list_group, source, name_norm, lat, lon, source_rank as list_rank
    from keyed
    where registry_kind = 'facility_list' and lat is not null
),

same_facility as (
    select l.own_establishment_id, w.own_establishment_id as into_establishment_id
    from list_row as l
    join list_row as w
        on w.city_code = l.city_code
        and w.source <> l.source
        and w.list_rank < l.list_rank
        and abs(w.lat - l.lat) < 0.0015 and abs(w.lon - l.lon) < 0.002
        and (
            -- 公共施設一覧には学校・保育所も載るので、名称が同じなら種類の違う一覧どうしもまとめる
            w.name_norm = l.name_norm
            or (w.list_group = l.list_group
                and (contains(w.name_norm, l.name_norm) or contains(l.name_norm, w.name_norm)))
        )
    where {{ distance_m('l.lat', 'l.lon', 'w.lat', 'w.lon') }} <= 150
    qualify row_number() over (
        partition by l.own_establishment_id order by w.list_rank, w.own_establishment_id
    ) = 1
),

-- 同じ施設の売店・部門ごとの食品の許可
food_row as (
    select distinct own_establishment_id, city_code, phone_key, address_key, name_norm
    from keyed
    where registry_kind = 'food' and phone_key is not null and address_key <> ''
),

same_stall as (
    select l.own_establishment_id, w.own_establishment_id as into_establishment_id
    from food_row as l
    join food_row as w
        on w.city_code = l.city_code
        and w.phone_key = l.phone_key
        and w.address_key = l.address_key
        and w.own_establishment_id <> l.own_establishment_id
        and (length(w.name_norm), w.own_establishment_id) < (length(l.name_norm), l.own_establishment_id)
    where len(list_filter(
        range(1, least(length(w.name_norm), length(l.name_norm)) + 1),
        lambda i: w.name_norm[:i] = l.name_norm[:i]
    )) >= 4
    qualify row_number() over (
        partition by l.own_establishment_id order by length(w.name_norm), w.own_establishment_id
    ) = 1
),

-- まとめ先がさらにまとめられているときは、その先まで 1 段たどる
stall_target as (
    select s.own_establishment_id, coalesce(t.into_establishment_id, s.into_establishment_id) as into_establishment_id
    from same_stall as s
    left join same_stall as t on t.own_establishment_id = s.into_establishment_id
),

-- 食品衛生申請等システムの行のうち、自治体の台帳にもある店。自治体の台帳は番地を丁目までしか書かないことがあるので、
-- 同じ町名で番地の一方が他方の頭と同じなら同じ住所とみなす
mhlw_row as (
    select distinct own_establishment_id, city_code, name_norm, phone_key, address_town, address_numbers, registry_source
    from keyed
    where registry_kind = 'food' and address_town is not null
),

same_shop as (
    select l.own_establishment_id, w.own_establishment_id as into_establishment_id
    from mhlw_row as l
    join mhlw_row as w
        on w.city_code = l.city_code
        and w.address_town = l.address_town
        and w.registry_source <> 'mhlw'
        and (w.name_norm = l.name_norm or w.phone_key = l.phone_key)
    where l.registry_source = 'mhlw'
        -- 自治体の台帳と名称・住所がそろってすでに同じ店のものは動かさない
        and l.own_establishment_id not in (select own_establishment_id from mhlw_row where registry_source <> 'mhlw')
        and (l.address_numbers[1:len(w.address_numbers)] = w.address_numbers
            or w.address_numbers[1:len(l.address_numbers)] = l.address_numbers)
        and len(list_filter(
            range(1, least(length(w.name_norm), length(l.name_norm)) + 1),
            lambda i: w.name_norm[:i] = l.name_norm[:i]
        )) >= 4
    qualify row_number() over (
        partition by l.own_establishment_id
        order by w.name_norm = l.name_norm desc, len(w.address_numbers) desc, w.own_establishment_id
    ) = 1
),

shop_target as (
    select s.own_establishment_id, coalesce(t.into_establishment_id, s.into_establishment_id) as into_establishment_id
    from same_shop as s
    left join stall_target as t on t.own_establishment_id = s.into_establishment_id
)

select
    coalesce(
        s.into_establishment_id, sh.into_establishment_id, sst.into_establishment_id, st.into_establishment_id,
        k.own_establishment_id
    ) as establishment_id,
    k.* exclude (bt, own_establishment_id)
from keyed as k
left join same_facility as s using (own_establishment_id)
left join shop_target as sh using (own_establishment_id)
left join stall_target as st using (own_establishment_id)
-- 売店・部門のまとめ先が自治体の台帳の店にまとめられたときは、その店まで動かす
left join shop_target as sst on sst.own_establishment_id = st.into_establishment_id
