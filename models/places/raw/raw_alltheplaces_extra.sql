{# data/alltheplaces_extra/ に置いた AllThePlaces のスパイダーの出力（scrapy crawl -O の GeoJSON）を、
   alltheplaces.places.place と同じ列にしたもの。上流に入る前のスパイダーを手元で回した結果を、上流と同じ扱い
   （official_store_list の根拠）で読むため。ファイルが無ければ 0 行。
   format を書かないと、DuckDB 2.0 は .geojson を feature ごとの行として読み、features が NULL になる #}

{% set files = run_query("select count(*) from glob('data/alltheplaces_extra/*.geojson')").columns[0].values()[0] if execute else 0 %}

{% if files %}
with feature as (
    select unnest(features) as f
    from read_json('data/alltheplaces_extra/*.geojson', format = 'unstructured', columns = {features: 'JSON[]'}, maximum_object_size = 1000000000)
)
select
    (f->>'$.properties."@spider"') || '/' || (f->>'$.id') as place_id,
    f->>'$.properties."@spider"' as spider,
    coalesce(f->>'$.properties."brand:ja"', f->>'$.properties.brand') as brand_name,
    f->>'$.properties."brand:wikidata"' as brand_wikidata,
    coalesce(f->>'$.properties."name:ja"', f->>'$.properties.name') as name,
    coalesce(f->>'$.properties."branch:ja"', f->>'$.properties.branch') as branch,
    k.category_key,
    f->>('$.properties.' || k.category_key) as category,
    false as is_unattended,
    coalesce(
        f->>'$.properties."addr:full"',
        nullif(concat_ws(' ', f->>'$.properties."addr:province"', f->>'$.properties."addr:city"',
            f->>'$.properties."addr:street_address"'), '')
    ) as full_address,
    f->>'$.properties.phone' as phone,
    f->>'$.properties.website' as website,
    f->>'$.properties.opening_hours' as opening_hours,
    (f->>'$.geometry.coordinates[1]')::double as latitude,
    (f->>'$.geometry.coordinates[0]')::double as longitude,
    current_date as run_date
from feature
cross join lateral (
    select case
        when f->>'$.properties.shop' is not null then 'shop'
        when f->>'$.properties.amenity' is not null then 'amenity'
        when f->>'$.properties.office' is not null then 'office'
        when f->>'$.properties.leisure' is not null then 'leisure'
        when f->>'$.properties.healthcare' is not null then 'healthcare'
        when f->>'$.properties.craft' is not null then 'craft'
    end as category_key
) as k
{% else %}
select
    null::varchar as place_id, null::varchar as spider, null::varchar as brand_name, null::varchar as brand_wikidata,
    null::varchar as name, null::varchar as branch, null::varchar as category_key, null::varchar as category,
    null::boolean as is_unattended, null::varchar as full_address, null::varchar as phone, null::varchar as website,
    null::varchar as opening_hours, null::double as latitude, null::double as longitude, null::date as run_date
limit 0
{% endif %}
