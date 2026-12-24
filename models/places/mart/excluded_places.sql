{# places に載せなかった行。1 行が Overture の行 1 つか、公的な施設一覧の施設 1 つで、載せなかった理由（exclude_reason）を持つ。
   範囲は places と同じ全国の区市町村で、台帳の店と対応の付かなかった Overture の行のうち除外の理由のあるものと、
   店舗データの範囲の外の一覧の施設。
   理由の決め方は int_overture_store と int_overture_disposition にある。
   - unattended: 人のいない設備（ATM・駐車場・コインロッカーなど）
   - no_industry: 分類から産業分類の中分類が決まらない
   - out_of_city: 住所の区市町村と位置の区市町村が食い違う
   - duplicate: 別の行と同じ店の重複。まとめ先の poi_id を duplicate_of に持つ
   - low_confidence: Overture のデータセットが確からしさが低いとした
   - closed_signal: Overture が閉店としているか、Web サイトが無くなっているか、Foursquare 由来の行を Foursquare が閉店としている
   - out_of_scope: 公共施設一覧の土地・公園・緑地・駐車場など、店舗データの範囲の外の施設（int_registry_permit の
     is_out_of_scope）。Overture の列は NULL
   - not_public: 会社の中の売店・食堂など、一般の客が入れない食品の台帳の店（int_registry_permit の is_not_public）。
     同じ店にまとめた別の許可が店として載るもの（百貨店の社員食堂と食品売場）は除く。Overture の列は NULL
   - not_store: 駅・バス停・空港やロビーのラウンジなど、店でない交通の施設
   - defunct_brand: ブランドが無くなった店（reference/places/defunct_brands.csv）
   - not_in_official_list: 公式の店舗一覧が全店を載せているチェーンの名前なのに、一覧の店が近くに無い（閉店した店か、
     位置のずれた二重の点。reference/places/complete_chains.csv） #}

{#- まとめた許可のうち、名称などを採る行の順。ビルドごとに変わらないよう決め切る -#}
{%- set row_order = "struct_pack(n := name, a := coalesce(address, ''), p := coalesce(phone, ''), y := lat, x := lon)" %}

with overture_row as (

select
    d.poi_id,
    d.exclude_reason,
    d.duplicate_of,
    d.duplicate_rule,
    d.duplicate_distance_m,
    d.city_code,
    {{ local_government_code('d.city_code') }} as local_government_code,
    o.address_city_code,
    coalesce(o.name_ja, o.name) as name,
    o.address as full_address,
    o.latitude,
    o.longitude,
    split_part(o.phones, ' ', 1) as phone,
    o.websites,
    o.basic_category,
    d.industry_code,
    d.category_group,
    d.overture_id,
    d.overture_exclude_reason,
    o.confidence as overture_confidence,
    o.operating_status as overture_operating_status,
    o.source_licenses as overture_source_licenses,
    o.release as overture_release,
    w.website_status,
    a.alltheplaces_id,
    st_point(o.longitude, o.latitude) as geometry
from {{ ref('int_overture_disposition') }} as d
join {{ ref('int_overture') }} as o on o.id = d.overture_id
left join {{ ref('int_website_check') }} as w using (overture_id)
left join {{ ref('int_alltheplaces_match') }} as a using (overture_id)
where d.exclude_reason is not null
),

out_of_scope as (
    select
        md5('registry:' || establishment_id) as poi_id,
        case when bool_or(is_not_public) then 'not_public' else 'out_of_scope' end as exclude_reason,
        any_value(city_code) as city_code,
        {{ local_government_code('any_value(city_code)') }} as local_government_code,
        arg_min(name, {{ row_order }}) as name,
        arg_min(address, {{ row_order }}) as full_address,
        arg_min(lat, {{ row_order }}) as latitude,
        arg_min(lon, {{ row_order }}) as longitude,
        arg_min(phone, {{ row_order }}) as phone,
        string_agg(distinct source, ' / ' order by source) as registry_sources
    from {{ ref('int_registry_permit') }}
    group by establishment_id
    -- 同じ店にまとめた別の許可が店として載るものは除外しない（百貨店の社員食堂と食品売場など）
    having bool_or(is_out_of_scope or is_not_public) and not bool_or(is_store)
)

select * from (
    select * from overture_row
    union all by name
    select *, st_point(longitude, latitude) as geometry from out_of_scope
)
order by st_hilbert(coalesce(longitude, 0), coalesce(latitude, 0), {'min_x': 122.0, 'min_y': 20.0, 'max_x': 154.0, 'max_y': 46.0}::box_2d)
