{# 台帳の許可を店ごとにまとめる。同じ区市町村で、名称（name_norm）と住所（町名と番地）が同じ行を 1 店とする。
   同じ店が業種ごと・更新ごとに複数の許可を持つので、許可の数ではなく店の数で数えるため。
   店の許可・届出（is_store）だけを残す（どの許可を残すか、有効とみなすかは int_registry_permit にある）。
   industry_code は許可の産業分類（permit_industry_code）のうち、旅館 75 > 理美容・クリーニング 78 > 学校 81 > 医療 83 > 介護・保育 85 > 飲食店 76
   > 持ち帰り 77 > 食料品小売 58 の順で先のもの（飲食店がパンを焼けば菓子製造業の許可も持つ）。ただしコンビニか
   百貨店・総合スーパーの届出のある店は、店の中の調理で飲食店営業の許可を持っていても 58 にする。
   opened_on は店を開けた日とみなせる日。都の食品の台帳の新規の許可日と、環境衛生の台帳の確認・許可日のうち一番古いもの。
   営業者が替わったときも新規の許可になるので、その店を今の営業者が開けた日になる。
   2021 年 6 月の食品衛生法の改正のあと、許可の期限を迎えた店は新しい区分で許可を取り直し、台帳には新規として載る。
   取り直しと開業を区別できないので、var food_permit_reissue_from（2021-06-01）以降の新規の許可日は使わない。
   更新の許可を持つ店は、新規の許可が台帳から消えていて開けた日がわからないので NULL にする。
   permit_closed_on は食品衛生申請等システムか、廃業日を載せている自治体の台帳にある廃業の日。届出は許可ごとに出るので、店の営業が続いている見込みの
   あるときは NULL にする（廃業日を載せている同じ台帳に有効な許可が残る、食品以外の台帳・一覧に有効な行がある、廃業の日以後の許可日がある）。
   廃業日の無い自治体の台帳は更新が遅く、廃業の後も許可が載っていることがあるので、廃業より前の許可が残っていても入れる。 #}

{#- 区別した値を並べてつなぐのは string_agg(distinct … order by …) ではなく list で書く。全国の 100 万店を
    複数のスレッドでまとめると、string_agg の distinct と order by の状態がメモリに収まらない #}

{#- 同じ順位の行が複数あるときに採る行がビルドごとに変わると、突き合わせの結果と place_history が中身の変化なしに変わる。
    1 行を選ぶところは名称と住所まで見て順位を決め切り、最も多い値は、同数なら小さい方にする -#}
{%- set list_order = "struct_pack(r := source_rank, n := name, a := coalesce(address, ''))" %}
{%- set name_order = "struct_pack(r := source_rank * 1000 + length(name_norm), n := name, a := coalesce(address, ''))" %}

with permit as (
    select * from {{ ref('int_registry_permit') }}
),

establishment as (
    select
        establishment_id,
        city_code,
        any_value(city_name) as city_name,
        case
            when bool_or(registry_kind = 'facility_list') then arg_min(name, {{ list_order }})
            -- 同じ施設の売店をまとめた店は、名称の短い方（施設の名前に近い方）を採る
            when count(distinct name_norm) > 1 then arg_min(name, struct_pack(r := length(name_norm), n := name))
            else mode(name order by name)
        end as name,
        case when bool_or(registry_kind = 'facility_list') then arg_min(address, {{ list_order }})
            else mode(address order by address) end
            as address,
        mode(phone order by phone) filter (where phone_key is not null) as phone,
        mode(phone_key order by phone_key) as phone_key,
        -- 座標が細かい行の座標を採る
        arg_min(struct_pack(lat, lon, is_coarse_location), struct_pack(c := is_coarse_location, r := source_rank, lat, lon))
            filter (where lat is not null) as location,
        bool_or(is_valid) as is_valid,
        bool_or(is_expired_after_list) and max(closed_date) is null as is_expired_after_list,
        nullif(array_to_string(list_sort(list_distinct(list(registry_kind))), ', '), '') as registry_kinds,
        case
            when bool_or(permit_industry_code in ('75', '78', '81', '83', '85')) then min(permit_industry_code) filter (
                where permit_industry_code in ('75', '78', '81', '83', '85'))
            when bool_or(is_retail_chain) then '58'
            -- 順位の無い分類（宅地建物取引業者の 68 など）も残すよう、else を置く。arg_min は順位が NULL の行を見ない。
            -- 同じ順位の分類が複数あるときは、ビルドごとに変わらないようコードの小さい方を採る
            else arg_min(permit_industry_code, (case permit_industry_code
                when '76' then 1 when '77' then 2 when '58' then 3 when '60' then 4 else 5 end, permit_industry_code))
                filter (where permit_industry_code is not null)
        end as industry_code,
        nullif(array_to_string(list_sort(list_distinct(list(application_type))), ' / '), '') as application_types,
        {%- set opening_permit %}
            registry_kind = 'sanitation'
            or (application_type = '新規' and permit_date < date '{{ var("food_permit_reissue_from") }}')
        {%- endset %}
        case when count(*) filter (where application_type = '更新') = 0
            then min(permit_date) filter (where {{ opening_permit }})
        end as opened_on,
        case when count(*) filter (where application_type = '更新') = 0
            then arg_min(case when registry_kind = 'sanitation' then 'sanitation_permit' else 'food_permit_new' end,
                struct_pack(d := permit_date, k := registry_kind)) filter (where {{ opening_permit }})
        end as opened_on_basis,
        mode(building order by building) as building,
        -- 有効な許可・一覧の行の法人番号が 1 つに決まるときだけ、店の運営者の法人番号にする
        case when count(distinct legal_entity_number) filter (where is_valid) = 1
            then min(legal_entity_number) filter (where is_valid) end as legal_entity_number,
        count(*) as permit_count,
        count(*) filter (where is_valid) as valid_permit_count,
        nullif(array_to_string(list_sort(list_distinct(list(business_type))), ' / '), '') as business_types,
        max(permit_date) as permit_date_latest,
        min(permit_date) as permit_date_first,
        max(expire_date) as expire_date_latest,
        case
            when count(*) filter (where is_valid and (registry_source = 'mhlw' or registry_kind <> 'food' or has_closed_dates)) = 0
                and coalesce(max(permit_date) filter (where is_valid) < max(closed_date), true)
                then max(closed_date)
        end as permit_closed_on,
        max(source_as_of) as source_as_of,
        min(registry_source) as registry_source,
        nullif(array_to_string(list_sort(list_distinct(list(source))), ' / '), '') as registry_sources,
        nullif(array_to_string(list_sort(list_distinct(list(license_id))), ', '), '') as registry_license_ids,
        arg_min(name_norm, {{ name_order }}) as name_norm,
        arg_min(name_core, {{ name_order }}) as name_core,
        arg_min(has_brand, {{ name_order }}) as has_brand,
        arg_min(name_bigrams, {{ name_order }}) as name_bigrams,
        arg_min(romaji_core, {{ name_order }}) as romaji_core,
        arg_min(name_romaji, {{ name_order }}) as name_romaji,
        arg_min(address_town, {{ name_order }}) as address_town,
        arg_min(address_numbers, {{ name_order }}) as address_numbers,
        mode(address_text order by address_text) as address_text,
        -- 公的な施設一覧の行を含む店は、名称・住所を採る一覧（source_rank が先の行）の種類とコード（学校コード・事業所番号・
        -- 医療情報ネットの ID など。コードの無い一覧は NULL）
        arg_min(struct_pack(list_group := list_group, license_no := license_no),
            struct_pack(r := source_rank, g := list_group, c := coalesce(license_no, '')))
            filter (where registry_kind = 'facility_list') as list_row
    from permit
    where is_store
    group by establishment_id, city_code
)

select
    * exclude (location, list_row),
    list_row.list_group as list_source,
    list_row.license_no as list_code,
    location.lat as lat,
    location.lon as lon,
    coalesce(location.is_coarse_location, false) as is_coarse_location
from establishment
