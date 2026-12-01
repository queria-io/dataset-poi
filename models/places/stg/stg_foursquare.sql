{# raw_foursquare を、突き合わせ（mart）が読む形で渡すビュー。 #}

select * from {{ ref('raw_foursquare') }}
