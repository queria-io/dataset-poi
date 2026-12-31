{# 店の照合に使うキー。名前と住所の書き方の揺れをそろえる #}

{# 名前の英数字だけ。法人格・店を指す語・番号を除く #}
{% macro name_words(name) -%}
    trim(regexp_replace(regexp_replace(regexp_replace(regexp_replace(lower(strip_accents({{ name }})), '&', ' and ', 'g'), '[''’.`]', '', 'g'), '[^a-z0-9]+', ' ', 'g'), '\b(inc|llc|corp|corporation|ltd|co|the|no|nyc|ny|\d{4,})\b', '', 'g'))
{%- endmacro %}

{% macro name_key(name) -%}
    replace({{ name_words(name) }}, ' ', '')
{%- endmacro %}

{# 業態を表す語を除いた名前。残らなければ NULL #}
{% macro name_core(name) -%}
    nullif(replace(regexp_replace({{ name_words(name) }}, '\b(restaurant|restaurants|cafe|caffe|coffee|deli|delicatessen|grocery|groceries|market|supermarket|store|shop|mini|mart|minimart|minimarket|saloon|food|foods|pizza|pizzeria|bar|grill|lounge|kitchen|bakery|gourmet|express|and|of|new|york|convenience|meat|fish|farm|corner|house|chinese|sushi|tea|juice)\b', '', 'g'), ' ', ''), '')
{%- endmacro %}

{% macro postal_key(postal_code) -%}
    regexp_extract({{ postal_code }}, '^\d{5}')
{%- endmacro %}

{# 番地。クイーンズの「37-05」は「3705」とも書くのでハイフンを除き、ほかの区の「123-125」は始めの番地にする #}
{% macro house_number(address, postal_code) -%}
    case
        when regexp_matches({{ postal_code }}, '^11[01346]')
            then replace(regexp_extract(trim({{ address }}), '^\d+(-\d{2,3})?'), '-', '')
        else regexp_extract(trim({{ address }}), '^\d+')
    end
{%- endmacro %}

{# 通りの名前の始めの語。方角・「Street」・序数の語尾を除く #}
{% macro street_key(address) -%}
    regexp_extract(regexp_replace(regexp_replace(regexp_replace(regexp_replace(lower(trim({{ address }})), '^\d+(-\d+)?[a-z]?\s+', ''), 'avenue of the americas|ave of the americas', '6'), '\b(n|s|e|w|ne|nw|se|sw|north|south|east|west|saint|street|st)\b\.?\s*', '', 'g'), '(\d+)\s*(st|nd|rd|th)\b', '\1', 'g'), '[a-z0-9]+')
{%- endmacro %}

{# 番地と通りと郵便番号。番地が無ければ NULL #}
{% macro address_key(address, postal_code) -%}
    case
        when {{ house_number(address, postal_code) }} not in ('', '0') and {{ street_key(address) }} <> '' and {{ postal_key(postal_code) }} <> ''
            then {{ house_number(address, postal_code) }} || ' ' || {{ street_key(address) }} || ' ' || {{ postal_key(postal_code) }}
    end
{%- endmacro %}

{% macro phone_key(phone) -%}
    case when length(regexp_replace({{ phone }}, '\D', '', 'g')) >= 10 then right(regexp_replace({{ phone }}, '\D', '', 'g'), 10) end
{%- endmacro %}

{# 2 つの名前が同じ店を指すか（同じ住所の店どうしに使う） #}
{% macro similar_names(a, b) -%}
    (
        {{ a }}.name_key = {{ b }}.name_key
        or jaro_winkler_similarity({{ a }}.name_key, {{ b }}.name_key) >= 0.92
        or {{ a }}.name_core = {{ b }}.name_core
        or (length({{ a }}.name_core) >= 4 and (contains({{ b }}.name_key, {{ a }}.name_core) or contains({{ b }}.name_core, {{ a }}.name_core)))
        or (length({{ b }}.name_core) >= 4 and (contains({{ a }}.name_key, {{ b }}.name_core) or contains({{ a }}.name_core, {{ b }}.name_core)))
    )
{%- endmacro %}

{# 住所の書き方が違っていても同じ店とみなせるほど、名前と位置が近いか。
   名前が同じなら 200m 以内、業態の語だけが違うか 1 文字違いなら 50m 以内とする。
   後者では、通りの名前を店の名前にした別の店を結ばないよう、名前が住所に含まれるものを除く #}
{% macro same_names_nearby(a, b) -%}
    (
        length({{ a }}.name_core) >= 4 and length({{ b }}.name_core) >= 4
        and (
            ({{ a }}.name_key = {{ b }}.name_key and {{ distance_m(a, b) }} < 200)
            or (
                {{ distance_m(a, b) }} < 50
                and ({{ a }}.name_core = {{ b }}.name_core
                    or (length({{ a }}.name_core) >= 6 and levenshtein({{ a }}.name_core, {{ b }}.name_core) <= 1))
                and not contains({{ name_key(a ~ '.full_address') }}, {{ a }}.name_core)
                and not contains({{ name_key(b ~ '.full_address') }}, {{ b }}.name_core)
            )
        )
    )
{%- endmacro %}

{% macro distance_m(a, b) -%}
    111320 * sqrt(pow({{ a }}.latitude - {{ b }}.latitude, 2) + pow(({{ a }}.longitude - {{ b }}.longitude) * cos(radians({{ a }}.latitude)), 2))
{%- endmacro %}

{# 約 200m の升目。隣の升目と合わせて近くの店を探す #}
{% macro grid(column) -%}
    floor({{ column }} / 0.002)::int
{%- endmacro %}
