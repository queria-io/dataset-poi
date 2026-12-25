{# places.landmarks の元になる行（Overture の店でない場所と、公的な一覧の場所）。Wikidata の項目との対応（int_wikidata_match）に
   使うため、landmark から分けた。landmark_key は source と source_id（一覧でコードの無い行は名前と座標）から作る #}

with overture as (
    select
        'overture' as source,
        o.id as source_id,
        coalesce(o.name_ja, o.name) as name,
        o.address,
        o.city_code,
        o.latitude,
        o.longitude,
        o.basic_category,
        case
            when s.pre_exclude_reason <> 'unattended' then null
            when o.taxonomy_primary = 'atm' or o.basic_category = 'atm' then 'atm'
            when o.basic_category = 'parking' then 'parking'
            when o.taxonomy_primary = 'package_locker' then 'locker'
            when o.taxonomy_primary = 'rental_kiosk' then 'kiosk'
            when o.taxonomy_primary = 'photo_booth_rental' or coalesce(o.name, '') like '%証明写真%' then 'photo_booth'
            else 'other'
        end as unattended_kind,
        o.confidence as overture_confidence,
        o.source_licenses as license_ids
    from {{ ref('int_overture_store') }} as s
    join {{ ref('int_overture') }} as o on o.id = s.overture_id
    where s.pre_exclude_reason in ('unattended', 'no_industry')
      and s.overture_exclude_reason is null
      and not s.has_closed_signal
      and coalesce(o.name_ja, o.name, '') <> ''
      and s.overture_id not in (select overture_id from {{ ref('int_registry_overture') }})
),

listed as (
    select
        source,
        source_id,
        name,
        address,
        city_code,
        lat as latitude,
        lon as longitude,
        null as basic_category,
        case when source = 'aed' then 'aed' end as unattended_kind,
        null as overture_confidence,
        license_id as license_ids
    from {{ ref('stg_landmark_list') }}
    where coalesce(name, '') <> ''
)

select
    source || ':' || coalesce(source_id, name || '@' || latitude || ',' || longitude) as landmark_key,
    *
from (
    select * from overture
    union all by name
    select * from listed
)
