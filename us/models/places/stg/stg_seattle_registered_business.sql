{# シアトル市の事業免許に、業種を問わず照合のキーを付ける。座標は無い。
   個人の氏名とみられる名前（「姓 名」の順の事業者の姓で終わる名前を含む）と、中の店と名前や住所が同じになるホテル（NAICS 721）は除く #}

select
    city_account_number as source_id,
    trim(regexp_replace(trade_name, '\s+', ' ', 'g')) as name,
    trim(regexp_replace(street_address, '\s+', ' ', 'g')) as full_address,
    zip as postal_code,
    null::double as latitude,
    null::double as longitude,
    {{ name_key('trade_name') }} as name_key,
    {{ name_core('trade_name') }} as name_core,
    {{ address_key('street_address', 'zip') }} as address_key
from {{ ref('raw_seattle_businesses') }}
where trade_name is not null
    and coalesce(naics_code, '') not like '721%'
    and not {{ is_owner_name('trade_name', 'business_legal_name') }}
    and not (
        regexp_extract(upper(trade_name), '[A-Z]+$') = regexp_extract(upper(business_legal_name), '^[A-Z]+')
        and not {{ has_trade_word("concat_ws(' ', trade_name, business_legal_name)") }}
    )
