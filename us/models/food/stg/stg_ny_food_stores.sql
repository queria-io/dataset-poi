{# ニューヨーク州の食料品店の免許のうち、ニューヨーク市の分。
   店の名前の欄が免許を持つ人の名前と同じで、店や会社を表す語も数字も無いものは、個人の氏名のことがあるので空にする #}

select
    'ny_food_stores' as source,
    license_number as source_id,
    case
        when dba_name is distinct from entity_name
            or regexp_matches(upper(dba_name), '\d|&|\b(INC|LLC|CORP|CORPORATION|LTD|CO|COMPANY|LP|STORES?|MARKETS?|SUPERMARKET|MARKETPLACE|DELI|DELICATESSEN|GROCERY|FOODS?|SHOPS?|MART|MINIMART|PHARMACY|BAKERY|FARMS?|GOURMET|CENTER|MEATS?|FISH|SEAFOOD|CAFE|COFFEE|KITCHEN|CANDY|FRUITS?|VEGETABLES?|BODEGA|HALAL|TRADING|ENTERPRISES?|CONVENIENCE|EXPRESS|SMOKE|NEWS|GAS|PIZZA|PRODUCE|DISCOUNT|VARIETY|PLAZA|CORNER|IMPORTS?)\b')
            then trim(dba_name)
    end as name,
    'Retail food store' as category,
    trim(regexp_replace(concat_ws(' ', street_number, street_name), '[#\s]+', ' ', 'g')) as full_address,
    case county when 'NEW YORK' then '36061' when 'KINGS' then '36047' when 'QUEENS' then '36081' when 'BRONX' then '36005' when 'RICHMOND' then '36085' end as county_code,
    zip_code as postal_code,
    regexp_extract(georeference, '(-?[\d.]+)\)', 1)::double as latitude,
    regexp_extract(georeference, '\((-?[\d.]+)', 1)::double as longitude,
    'https://data.ny.gov/resource/9a8c-vfzj.json?license_number=' || license_number as source_url
from {{ ref('raw_ny_food_stores') }}
where county in ('NEW YORK', 'KINGS', 'QUEENS', 'BRONX', 'RICHMOND')
qualify row_number() over (partition by license_number order by estab_type desc) = 1
