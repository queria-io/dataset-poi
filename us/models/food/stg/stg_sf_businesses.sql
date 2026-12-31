{# サンフランシスコ市の事業者の登録。category は、持っている許可のうち飲食店と食料品店のものだけを並べる。
   業種は、本人が書いた産業分類が飲食・食料品・薬局などの小売ならそれを、違えば許可の種類から決める。市の外（空港など）は除く #}

with business as (
    select *,
        array_to_string(list_filter(
            list_transform(string_split(lic_code_descriptions_list, ';'), lambda x: trim(x)),
            lambda x: regexp_matches(x, 'RESTAURANT|RETAIL MKTS|SUPERMARKETS|BARS/TAVERNS|TAKE-OUTS|RETAIL BAKERIES|FAST FOOD OUTLETS')
        ), '; ') as category,
        left(self_reported_naics_code, 4) as naics,
        regexp_extract(location, '(-?[\d.]+)\)', 1)::double as latitude,
        regexp_extract(location, '\((-?[\d.]+)', 1)::double as longitude
    from {{ ref('raw_sf_businesses') }}
)
select
    'sf_businesses' as source,
    uniqueid as source_id,
    trim(dba_name) as name,
    category,
    trim(regexp_replace(full_business_address, '\s+', ' ', 'g')) as full_address,
    '06075' as county_code,
    business_zip as postal_code,
    latitude,
    longitude,
    case
        when naics in ('3118', '4451', '4452', '4453', '4551', '4552', '4561', '4571', '7224', '7225') then naics
        when regexp_matches(category, 'RESTAURANT|TAKE-OUTS|FAST FOOD') then '7225'
        when category like '%BAKERIES%' then '3118'
        when category like '%BARS/TAVERNS%' then '7224'
    end as industry_code,
    'https://data.sf.gov/resource/g8m3-pdis.json?$select=uniqueid,dba_name,full_business_address,business_zip,self_reported_naics_code,lic_code_descriptions_list&uniqueid=' || uniqueid as source_url
from business
where latitude is null or {{ in_san_francisco('latitude', 'longitude') }}
