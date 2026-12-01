{# 台帳と Overture の名称の比べ方。a / b は列名の頭（'r.' 'o.' 'o.alt_' など）で、
   pipelines/normalize.py が作った name_norm / name_core / has_brand / name_bigrams / romaji_core を読む。 #}

{# 屋号（name_core）が同じ。語尾を外すと屋号が残らない名前（「南口店」）は、外す前の名前の完全一致だけを認める #}
{% macro name_equal(a, b) -%}
    coalesce(case
        when not ({{ a }}has_brand and {{ b }}has_brand) then {{ a }}name_norm = {{ b }}name_norm
        else {{ a }}name_core = {{ b }}name_core
    end, false)
{%- endmacro %}

{# 名称が同じ店のものとみなせる。屋号が同じか、短い方が長い方に含まれるか、2 文字ずつの組の重なりが 6 割以上。
   含む方は、短い方が長い方の 4 分の 1 以上の長さのときに限る（「ラ」が「ラーメン〇〇」に含まれるのを避ける）。
   same_addr が真（町名と番地まで住所が同じ）なら長さの比を問わない #}
{% macro name_same(a, b, same_addr='false') -%}
    coalesce(case
        when not ({{ a }}has_brand and {{ b }}has_brand) then {{ a }}name_norm = {{ b }}name_norm
        when {{ a }}name_core = {{ b }}name_core then true
        when (contains({{ a }}name_core, {{ b }}name_core) or contains({{ b }}name_core, {{ a }}name_core))
            and ({{ same_addr }}
                or least(length({{ a }}name_core), length({{ b }}name_core)) * 4
                    >= greatest(length({{ a }}name_core), length({{ b }}name_core))) then true
        else len(list_intersect({{ a }}name_bigrams, {{ b }}name_bigrams))
            / len(list_distinct(list_concat({{ a }}name_bigrams, {{ b }}name_bigrams))) >= 0.6
    end, false)
{%- endmacro %}

{# ローマ字にした屋号が同じか、一方が他方を含む（「銀座ひらやま」と「Ginza Hirayama」）。
   含む方は、短い方が 5 文字以上で、長い方の半分以上の長さのときに限る。ローマ字にすると地名だけの点
   （「Ginza」「Setagaya」）が長い名前に含まれやすいので、漢字・かなの名前より厳しくする #}
{% macro romaji_same(a, b) -%}
    coalesce({{ a }}has_brand and {{ b }}has_brand and (
        {{ a }}romaji_core = {{ b }}romaji_core
        or (least(length({{ a }}romaji_core), length({{ b }}romaji_core)) >= 5
            and (contains({{ a }}romaji_core, {{ b }}romaji_core) or contains({{ b }}romaji_core, {{ a }}romaji_core))
            and least(length({{ a }}romaji_core), length({{ b }}romaji_core)) * 2
                >= greatest(length({{ a }}romaji_core), length({{ b }}romaji_core)))
    ), false)
{%- endmacro %}

{# 2 点の距離（m）。数百 m の範囲なので平面で近似する #}
{% macro distance_m(lat1, lon1, lat2, lon2) -%}
    6371000 * radians(sqrt(power(({{ lon2 }} - {{ lon1 }}) * cos(radians({{ lat1 }})), 2) + power({{ lat2 }} - {{ lat1 }}, 2)))
{%- endmacro %}

{# 電話番号を数字だけにする。+81 は 0 に戻す（「+81 (0)42-…」の国番号の後の 0 も落とす）。桁数は呼び手が確かめる #}
{% macro phone_digits(phone) -%}
    case
        when ltrim({{ phone }}) like '+81%' then '0' || ltrim(substr(regexp_replace({{ phone }}, '[^0-9]', '', 'g'), 3), '0')
        else regexp_replace({{ phone }}, '[^0-9]', '', 'g')
    end
{%- endmacro %}
