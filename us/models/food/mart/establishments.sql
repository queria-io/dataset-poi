{# 一覧から消えた店を残すため、前のビルドの行を引き継ぐ。ニューヨーク市と州の一覧には営業中の店しか載らない #}
{{ config(materialized = 'incremental', incremental_strategy = 'delete+insert', unique_key = ['source', 'source_id']) }}

with retrieved as (
    select max(retrieved_at)::date as retrieved_date from {{ ref('stg_source_files') }}
),
{% if is_incremental() %}
previous as (select * from {{ this }})
{% else %}
previous as (select null::varchar as source, null::varchar as source_id, null::date as first_listed_date, null::date as last_listed_date where false)
{% endif %}

select
    l.source, l.source_id, l.name, l.category, l.full_address, l.county_code, l.postal_code, l.latitude, l.longitude, l.phone,
    l.last_inspected_date, l.authorized_date, l.authorization_end_date, l.is_listed,
    case when l.is_listed then coalesce(p.first_listed_date, r.retrieved_date) else p.first_listed_date end as first_listed_date,
    case when l.is_listed then r.retrieved_date else p.last_listed_date end as last_listed_date,
    l.source_url
from {{ ref('int_establishment') }} as l
cross join retrieved as r
left join previous as p using (source, source_id)
{% if is_incremental() %}
union all by name
select * replace (false as is_listed) from previous
where (source, source_id) not in (select (source, source_id) from {{ ref('int_establishment') }})
{% endif %}
