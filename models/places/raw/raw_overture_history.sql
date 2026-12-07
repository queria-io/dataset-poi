{# Overture Maps の過去のリリースの、範囲の都道府県の外接矩形に入る日本の点。閉店の手がかりに使う。前のリリースにあって最新の
   リリースから消えた点は、閉店か統合のことが多い。配布元の S3 に残っているリリース（直近 2 か月ほど）のうち、
   overturemaps.places.place の最新のリリースより前のものを読む。同じ日の再リリース（.N）は最後のものだけを読む。
   S3 に届かない手元では POI_OVERTURE_HISTORY=0 で読まない（0 行） #}

{% if execute and env_var('POI_OVERTURE_HISTORY', '1') != '0' %}
    {% set current = run_query("select max(release) from overturemaps.places.place").columns[0].values()[0] %}
    {% set files = run_query(
        "with f as (select file, regexp_extract(file, 'release/(\\d{4}-\\d{2}-\\d{2}\\.\\d+)/', 1) as release"
        ~ " from glob('s3://overturemaps-us-west-2/release/*/theme=places/type=place/*.parquet'))"
        ~ " select file, release from f"
        ~ " where release < '" ~ current ~ "'"
        ~ " qualify split_part(release, '.', 2)::int = max(split_part(release, '.', 2)::int)"
        ~ " over (partition by split_part(release, '.', 1))"
        ~ " order by file"
    ) %}
{% else %}
    {% set files = [] %}
{% endif %}

{% if files | length > 0 %}
select
    p.id,
    p.names.primary as name,
    p.basic_category,
    st_y(p.geometry) as latitude,
    st_x(p.geometry) as longitude,
    regexp_extract(p.filename, 'release/(\d{4}-\d{2}-\d{2}\.\d+)/', 1) as release
from read_parquet([
    {%- for r in files %}'{{ r[0] }}'{{ ', ' if not loop.last }}{% endfor -%}
], hive_partitioning = false, filename = true) as p
where {{ in_bboxes(poi_bboxes(), 'p.bbox.xmin', 'p.bbox.ymin') }}
  and p.addresses[1].country = 'JP'
{% else %}
select
    null::varchar as id, null::varchar as name, null::varchar as basic_category, null::double as latitude,
    null::double as longitude, null::varchar as release
limit 0
{% endif %}
