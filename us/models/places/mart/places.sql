{# 1 行が 1 店。一覧の店、公式の店舗一覧か地図にだけ載る店の順に ID を作り、出典ごとに代表の行を 1 つ選んで列を埋める #}

with registry as (
    select
        s.poi_id,
        array_agg(r order by r.registry_rank) as rows,
        list_sort(list_distinct(array_agg(r.source))) as registry_sources,
        max(r.last_inspected_date) as last_inspected_date,
        min(r.authorized_date) as snap_authorized_date
    from {{ ref('place_source_ids') }} as s
    join {{ ref('int_registry') }} as r on r.source = s.source and r.source_id = s.source_id
    group by s.poi_id
),
{# 地図の行の代表。閉店の印が無く、業種が飲食店か食料品店で、一覧との対応が確かなものを選ぶ #}
overture as (
    select s.poi_id, o.*, m.match_rule, m.distance_m, count(*) over (partition by s.poi_id) as overture_count,
        list_contains(o.source_datasets, 'Foursquare') as is_foursquare,
        bool_or(not list_has_any(o.source_datasets, ['Foursquare', 'AllThePlaces'])) over (partition by s.poi_id) as has_overture,
        bool_or(list_contains(o.source_datasets, 'Foursquare')) over (partition by s.poi_id) as has_foursquare
    from {{ ref('place_source_ids') }} as s
    join {{ ref('int_overture') }} as o on s.source = 'overture' and o.overture_id = s.source_id
    left join {{ ref('int_registry_overture') }} as m using (overture_id)
    qualify row_number() over (
        partition by s.poi_id
        order by o.operating_status = 'permanently_closed', o.industry_code is null, coalesce(m.rule_rank, 0),
            coalesce(m.name_similarity, 0) desc, o.operating_status is distinct from 'open', o.confidence desc, o.overture_id
    ) = 1
),
alltheplaces as (
    select s.poi_id, a.*
    from {{ ref('place_source_ids') }} as s
    join {{ ref('int_alltheplaces') }} as a on s.source = 'alltheplaces' and a.alltheplaces_id = s.source_id
    qualify row_number() over (partition by s.poi_id order by a.opening_hours is null, a.alltheplaces_id) = 1
),
store as (
    select
        p.poi_id,
        r.rows is not null as in_registry,
        a.poi_id is not null as in_official_list,
        o.poi_id is not null as in_map,
        list_filter(r.rows, lambda x: x.name is not null)[1].name as registry_name,
        list_filter(r.rows, lambda x: x.latitude is not null and not x.has_map_location)[1] as located,
        list_filter(r.rows, lambda x: x.phone is not null)[1].phone as registry_phone,
        list_filter(r.rows, lambda x: x.industry_code is not null)[1].industry_code as registry_industry_code,
        r.*  exclude (poi_id),
        r.rows[1] as main,
        o,
        a
    from (select distinct poi_id from {{ ref('place_source_ids') }}) as p
    left join registry as r using (poi_id)
    left join overture as o using (poi_id)
    left join alltheplaces as a using (poi_id)
),
classified as (
    select *,
        case
            when registry_industry_code = '7225' and o.industry_code = '7224' then '7224'
            else coalesce(
                registry_industry_code, a.industry_code, o.industry_code,
                case when regexp_matches(lower(registry_name), '\b(deli|grocery|market|supermarket|mini ?mart|mini ?market|convenience|food)\b') then '4451' end
            )
        end as industry_code,
        case
            when registry_industry_code = '7225' and o.industry_code = '7224' then 'overture'
            when registry_industry_code is not null then 'registry'
            when a.industry_code is not null then 'alltheplaces'
            when o.industry_code is not null then 'overture'
            when regexp_matches(lower(registry_name), '\b(deli|grocery|market|supermarket|mini ?mart|mini ?market|convenience|food)\b') then 'name'
        end as industry_code_source,
        case when in_registry then 'registry' when in_official_list then 'official_store_list' else 'map_data' end as publish_basis
    from store
),
located as (
    select *,
        coalesce(located.latitude, a.latitude, o.latitude) as lat,
        coalesce(located.longitude, a.longitude, o.longitude) as lon
    from classified
)
select
    poi_id,
    case when in_registry and (in_official_list or in_map) then 'confirmed' when in_registry then 'registry_only' when in_official_list then 'official_store' else 'map_only' end as status,
    publish_basis,
    list_filter([case when in_registry then 'registry' end, case when in_official_list then 'official_store_list' end, case when in_map then 'map_data' end], lambda x: x is not null) as evidence,
    {# 市の一覧の未検査の店は、開業の前のことがある。ほかの出典にも載っていれば営業中とみなす #}
    case
        when publish_basis = 'map_data' then null
        when registry_sources = ['nyc_restaurants'] and last_inspected_date is null and not in_official_list and not in_map then null
        else true
    end as is_open,
    coalesce(registry_name, case when in_official_list then a.name end, o.name) as name,
    coalesce(main.full_address, a.full_address, o.full_address) as full_address,
    coalesce(main.county_code, a.county_code, o.county_code) as county_code,
    split_part(c.county_name, ',', 1) as county,
    {# 郡が空なのは、市の一覧で区が分からない店だけ #}
    coalesce(left(coalesce(main.county_code, a.county_code, o.county_code), 2), '36') as state_code,
    coalesce(main.postal_code, a.postal_code, o.postal_code) as postal_code,
    lat as latitude,
    lon as longitude,
    case when located.latitude is not null then 'registry' when a.latitude is not null then 'alltheplaces' when o.latitude is not null then 'overture' end as location_source,
    coalesce(registry_phone, o.phone, a.phone) as phone,
    coalesce(a.website, o.website) as website,
    industry_code,
    industry_code_source,
    main.category as registry_category,
    registry_sources,
    last_inspected_date,
    snap_authorized_date,
    publish_basis = 'map_data' and industry_code in ('7224', '7225') as registry_unlisted,
    list_filter([
        case when in_registry then 'registry' end,
        case when in_official_list then 'official_store_list' end,
        case when o.has_overture or (in_map and not in_official_list and not o.has_foursquare) then 'overture' end,
        case when o.has_foursquare then 'foursquare' end
    ], lambda x: x is not null) as existence_sources,
    len(existence_sources) as existence_source_count,
    o.overture_id,
    o.name as overture_name,
    o.basic_category,
    o.taxonomy_primary,
    o.confidence as overture_confidence,
    o.operating_status as overture_operating_status,
    o.source_licenses as overture_source_licenses,
    coalesce(o.overture_count, 0) as overture_count,
    o.match_rule,
    o.distance_m as match_distance_m,
    a.alltheplaces_id,
    a.brand_name as alltheplaces_brand,
    a.brand_wikidata,
    a.opening_hours,
    main.source_url,
    st_point(lon, lat) as geometry
from located
left join {{ ref('stg_county') }} as c on c.county_code = coalesce(main.county_code, a.county_code, o.county_code)
order by county_code, postal_code, poi_id
