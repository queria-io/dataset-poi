{# overturemaps.places.place の範囲の都道府県の行に、overturemaps.places.categories の産業分類（中分類）を付けたもの。
   exclude_reason（low_confidence / duplicate）と duplicate_of も読む。名称・住所・電話番号の正規化は int_overture が足す #}

select
    p.id,
    p.name,
    p.name_ja,
    p.basic_category,
    p.taxonomy_primary,
    coalesce(c1.industry_major_code, c0.industry_major_code) as industry_major_code,
    coalesce(c1.industry_code, c0.industry_code) as industry_code,
    coalesce(c1.is_unattended, c0.is_unattended, false) as is_unattended,
    p.confidence,
    p.operating_status,
    p.brand_name,
    p.full_address as address,
    p.city_and_county as address_locality,
    p.phones,
    p.websites,
    p.source_datasets,
    p.source_licenses,
    p.latitude,
    p.longitude,
    p.prefecture_code as pref_code,
    left(p.local_government_code, 5) as city_code,
    p.release,
    p.first_seen_date as first_seen_on,
    p.exclude_reason,
    p.duplicate_of
from overturemaps.places.place as p
left join overturemaps.places.categories as c1
    on c1.basic_category = p.basic_category and c1.taxonomy_primary = p.taxonomy_primary
left join overturemaps.places.categories as c0
    on c0.basic_category = p.basic_category and c0.taxonomy_primary is null
where p.prefecture_code in ({{ poi_codes() }})
