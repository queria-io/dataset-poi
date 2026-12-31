{# 名前が個人の氏名とみられるか。「姓,名」の形か、所有者の名前と同じで、すべての語が人の姓名に使われているもの。
   owners は所有者の名前の語の並びの一覧、person_words は「姓, 名」の形の所有者に出てくる語の一覧 #}
{% macro is_person(name) -%}
    (
        regexp_matches(upper({{ name }}), '^[A-Z''-]+,([A-Z]+( [A-Z]+)?| [A-Z]+ [A-Z])$')
        or (
            {{ name_core(name) }} = {{ name_key(name) }}
            and len(regexp_extract_all(upper({{ name }}), '[A-Z]{2,}')) between 2 and 4
            and list_contains(owners, list_sort(regexp_extract_all(upper({{ name }}), '[A-Z]{2,}')))
            and list_has_all(person_words, regexp_extract_all(upper({{ name }}), '[A-Z]{2,}'))
        )
    )
{%- endmacro %}

{# 店の名前が事業者の名前の語だけでできていて、どちらにも会社や業種を表す語が無いか。個人の氏名のことがある #}
{% macro is_owner_name(name, owner) -%}
    (
        list_has_all(regexp_extract_all(upper({{ owner }}), '[A-Z]+'), regexp_extract_all(upper({{ name }}), '[A-Z]+'))
        and not {{ has_trade_word("concat_ws(' ', " ~ name ~ ', ' ~ owner ~ ')') }}
    )
{%- endmacro %}

{# 数字か、会社や業種を表す語があるか #}
{% macro has_trade_word(text) -%}
    regexp_matches(upper({{ text }}), '\d|&|\b(INC|INCORPORAT\w*|LLC|CORP|CORPORATION|LTD|CO|COMPANY|LP|SALONS?|SPA|NAILS?|HAIR|BARBER\w*|BEAUTY|SKIN|TATTOO\w*|MASSAGE|BRAIDS|LASH\w*|BROWS?|WAX\w*|STUDIO|SHOP|CENTER|AUTO\w*|MOTORS?|CAR|COLLISION|BODY|SMOG|TIRES?|GARAGE|REPAIRS?|SERVICES?|CLEANERS?|LAUNDRY|LAUNDROMAT|WASH|DENTAL|DENTIST\w*|ORTHODONTI\w*|DDS|DMD|CLINIC|CARE|STORE|MARKET|BOUTIQUE|CLOTHING|FASHIONS?|SHOES?|JEWEL\w*|DESIGNS?|GALLERY|ANTIQUES?|VINTAGE|FLOWERS?|FLORAL|FLORIST\w*|GIFTS?|BOOKS?|RECORDS|MUSIC|TOYS|PETS?|BIKES?|CYCLES?|CYCLERY|FURNITURE|HARDWARE|SUPPLY|ELECTRONICS|WIRELESS|PHARMACY|DRUGS?|OPTICAL|OPTOMETR\w*|LIQUORS?|WINES?|SMOKE|GAS)\b')
{%- endmacro %}
