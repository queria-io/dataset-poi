{# ロサンゼルス郡の一覧。施設の売り場の許可（スーパーの肉売り場やパン売り場など、施設と同じ名前か同じ語で始まる名前、売り場を表す語だけの名前）は施設の 1 行にまとめ、
   施設の中の別の名前の店（フードコートの店など）は許可ごとに 1 行にする。個人の氏名とみられる名前と、名前の欄のメールアドレスは空にする #}

{% set department -%}
    '\b(dept|depts|department|main|seafood|produce|service|section|employee|cafeteria|prep|room|floor|lobby|snack|hot|cold|area|retail|sandwich|carniceria|tortilleria|taqueria|panaderia|tortilla|concession|commissary|storage)\b'
{%- endset %}

with record as (
    select * replace (
        case when not {{ is_person('PROGRAM_NAME') }} and PROGRAM_NAME not like '%@%.%' then trim(PROGRAM_NAME) end as PROGRAM_NAME,
        case when not {{ is_person('FACILITY_NAME') }} and FACILITY_NAME not like '%@%.%' then trim(FACILITY_NAME) end as FACILITY_NAME
    )
    from {{ ref('raw_la_food_facilities') }}
    cross join (
        select
            list(distinct list_sort(regexp_extract_all(upper(OWNER_NAME), '[A-Z]{2,}'))) as owners,
            {# 「姓, 名」の形の所有者に出てくる語 #}
            flatten(list(regexp_extract_all(upper(OWNER_NAME), '[A-Z]{2,}')) filter (
                where regexp_matches(upper(OWNER_NAME), '^[A-Z'' -]+,\s*[A-Z]{2,}(\s+[A-Z]+)?\s*$')
                    and not regexp_matches(upper(OWNER_NAME), ',\s*(INC|LLC|CORP|LTD|LP|LLP|PBC|CO|THE|DBA)\b')
            )) as person_words
        from {{ ref('raw_la_food_facilities') }}
    )
),
keyed as (
    select
        *,
        {'name_key': {{ name_key('PROGRAM_NAME') }}, 'name_core': {{ name_core('PROGRAM_NAME') }}, 'first_word': regexp_extract({{ name_words('PROGRAM_NAME') }}, '^[a-z0-9]{3,}')} as r,
        {'name_key': {{ name_key('FACILITY_NAME') }}, 'name_core': {{ name_core('FACILITY_NAME') }}, 'first_word': regexp_extract({{ name_words('FACILITY_NAME') }}, '^[a-z0-9]{3,}')} as f
    from record
),
store as (
    select *,
        coalesce({{ name_core('regexp_replace(lower(PROGRAM_NAME), ' ~ department ~ ", ' ', 'g')") }}, '') = ''
            or coalesce(r.first_word <> '' and r.first_word = f.first_word, false)
            or coalesce({{ similar_names('r', 'f') }}, false) as is_facility,
        case when is_facility then FACILITY_ID else RECORD_ID end as source_id
    from keyed
)
select
    'la_food_facilities' as source,
    source_id,
    case when is_facility then coalesce(FACILITY_NAME, PROGRAM_NAME) else PROGRAM_NAME end as name,
    PE_DESCRIPTION as category,
    trim(regexp_replace(FACILITY_ADDRESS, '\s+', ' ', 'g')) as full_address,
    '06037' as county_code,
    FACILITY_ZIP as postal_code,
    nullif(LATITUDE, 0) as latitude,
    nullif(LONGITUDE, 0) as longitude,
    layer_url || '/query?f=json&outFields=FACILITY_ID,FACILITY_NAME,RECORD_ID,PROGRAM_NAME,PE_DESCRIPTION,FACILITY_ADDRESS,FACILITY_CITY,FACILITY_ZIP&where='
        || case when is_facility then 'FACILITY_ID' else 'RECORD_ID' end || '%3D%27' || source_id || '%27' as source_url
from store
{# 施設の業種は、広い食料品店、飲食店、狭い食料品店の順に代表を選ぶ #}
qualify row_number() over (
    partition by source_id
    order by PE_DESCRIPTION like 'FOOD MKT RETAIL (2,000+%' desc, PE_DESCRIPTION like 'RESTAURANT%' desc, RECORD_ID
) = 1
