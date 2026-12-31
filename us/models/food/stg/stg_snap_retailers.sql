{# SNAP の取扱店のうち、ニューヨーク市・ロサンゼルス郡・サンフランシスコ市と、シアトル市のあるキング郡の分。履歴（2025 年末まで）と今の一覧を店の番号でつなぐ。
   業種は細かく分かれている履歴の値を使い、履歴に無い新しい店は今の一覧の値にする #}

with counties(state, county, county_code) as (
    values ('NY', 'NEW YORK', '36061'), ('NY', 'KINGS', '36047'), ('NY', 'QUEENS', '36081'), ('NY', 'BRONX', '36005'), ('NY', 'RICHMOND', '36085'),
        ('CA', 'LOS ANGELES', '06037'), ('CA', 'SAN FRANCISCO', '06075'), ('WA', 'KING', '53033')
),
history as (
    select
        "Record ID" as source_id,
        arg_max(trim("Store Name"), started) as name,
        arg_max("Store Type", started) as category,
        arg_max(trim(concat_ws(' ', "Street Number", trim("Street Name"))), started) as full_address,
        arg_max(state, started) as state,
        arg_max(county, started) as county,
        arg_max("Zip Code", started) as postal_code,
        arg_max(nullif("Latitude"::double, 0), started) as latitude,
        arg_max(nullif("Longitude"::double, 0), started) as longitude,
        min(started) as authorized_date,
        case when count(*) = count(ended) then max(ended) end as authorization_end_date
    from (
        select *, "State" as state, "County" as county,
            strptime("Authorization Date", '%m/%d/%Y')::date as started,
            strptime(nullif(trim("End Date"), ''), '%m/%d/%Y')::date as ended
        from {{ ref('raw_snap_history') }}
        where ("State", "County") in (select (state, county) from counties)
    )
    group by 1
)
select
    'snap_retailers' as source,
    source_id,
    coalesce(trim(c.Store_Name), h.name) as name,
    coalesce(h.category, c.Store_Type) as category,
    coalesce(trim(c.Store_Street_Address), h.full_address) as full_address,
    k.county_code,
    coalesce(c.Zip_Code, h.postal_code) as postal_code,
    coalesce(c.Latitude, h.latitude) as latitude,
    coalesce(c.Longitude, h.longitude) as longitude,
    h.authorized_date,
    case when c.Record_ID is null then h.authorization_end_date end as authorization_end_date,
    c.Record_ID is not null as is_listed
from history as h
full join (select *, Record_ID as source_id from {{ ref('raw_snap_current') }}) as c using (source_id)
join counties as k on k.state = coalesce(c.State, h.state) and k.county = coalesce(c.County, h.county)
