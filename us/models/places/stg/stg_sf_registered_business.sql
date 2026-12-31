{# サンフランシスコ市の事業者の登録に、業種を問わず照合のキーを付ける。
   店の名前が所有者の名前の語だけでできていて、どちらにも会社や業種を表す語が無いものは、個人の氏名のことがあるので除く #}

select
    uniqueid as source_id,
    trim(dba_name) as name,
    trim(regexp_replace(full_business_address, '\s+', ' ', 'g')) as full_address,
    business_zip as postal_code,
    regexp_extract(location, '(-?[\d.]+)\)', 1)::double as latitude,
    regexp_extract(location, '\((-?[\d.]+)', 1)::double as longitude,
    {{ name_key('dba_name') }} as name_key,
    {{ name_core('dba_name') }} as name_core,
    {{ address_key('full_business_address', 'business_zip') }} as address_key
from {{ ref('raw_sf_businesses') }}
where (latitude is null or {{ in_san_francisco('latitude', 'longitude') }})
    and not {{ is_owner_name('dba_name', 'ownership_name') }}
