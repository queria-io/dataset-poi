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
    and (
        not list_has_all(regexp_extract_all(upper(ownership_name), '[A-Z]+'), regexp_extract_all(upper(dba_name), '[A-Z]+'))
        or regexp_matches(upper(concat_ws(' ', dba_name, ownership_name)), '\d|&|\b(INC|INCORPORAT\w*|LLC|CORP|CORPORATION|LTD|CO|COMPANY|LP|SALONS?|SPA|NAILS?|HAIR|BARBER\w*|BEAUTY|SKIN|TATTOO\w*|MASSAGE|BRAIDS|LASH\w*|BROWS?|WAX\w*|STUDIO|SHOP|CENTER|AUTO\w*|MOTORS?|CAR|COLLISION|BODY|SMOG|TIRES?|GARAGE|REPAIRS?|SERVICES?|CLEANERS?|LAUNDRY|LAUNDROMAT|WASH|DENTAL|DENTIST\w*|ORTHODONTI\w*|DDS|DMD|CLINIC|CARE|STORE|MARKET|BOUTIQUE|CLOTHING|FASHIONS?|SHOES?|JEWEL\w*|DESIGNS?|GALLERY|ANTIQUES?|VINTAGE|FLOWERS?|FLORAL|FLORIST\w*|GIFTS?|BOOKS?|RECORDS|MUSIC|TOYS|PETS?|BIKES?|CYCLES?|CYCLERY|FURNITURE|HARDWARE|SUPPLY|ELECTRONICS|WIRELESS|PHARMACY|DRUGS?|OPTICAL|OPTOMETR\w*|LIQUORS?|WINES?|SMOKE|GAS)\b')
    )
