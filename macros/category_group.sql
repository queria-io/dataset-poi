{# 地図で絞り込むための利用者向けの分類。産業分類の中分類（industry_code）から決め、中分類だけでは分けられない
   ものは Overture の基本カテゴリ（basic_category）と台帳の業種（business_types）で分ける。
   - 78 洗濯・理容・美容・浴場業は、クリーニング所の許可か Overture の laundry_service をクリーニング、残りを理美容にする
   - 59 機械器具小売業の自動車・部品の販売、60 その他の小売業のガソリンスタンドは自動車にする
   - 85 のうち保育所・児童館・子育て施設は教育にする
   - 医療情報ネットの薬局（60）は医療にする
   - 区市町村の公共施設一覧の施設は、産業分類が決まらなくても公共にする
   それ以外で industry_code が NULL なら NULL。 #}
{% macro category_group(industry_code, basic_category, business_types) -%}
    case
        when coalesce({{ business_types }}, '') like '%公共施設%' and {{ industry_code }} is null then '公共'
        when {{ industry_code }} is null then null
        when {{ industry_code }} in ('76', '77') then '飲食'
        when {{ industry_code }} = '58' then '食料品小売'
        when {{ industry_code }} = '78'
            and (coalesce({{ business_types }}, '') like '%クリーニング所%'
                or coalesce({{ basic_category }}, '') in ('laundry_service', 'dry_cleaning', 'laundromat'))
            then 'クリーニング'
        when {{ industry_code }} = '78' then '理美容'
        when {{ industry_code }} = '89'
            or ({{ industry_code }} = '59' and coalesce({{ basic_category }}, '') in (
                'auto_dealer', 'vehicle_dealer', 'vehicle_parts_store', 'automotive_service', 'car_dealer'))
            or ({{ industry_code }} = '60' and coalesce({{ basic_category }}, '') in ('fueling_station', 'gas_station'))
            then '自動車'
        when {{ industry_code }} = '60' and coalesce({{ business_types }}, '') like '%医療機関(薬局)%' then '医療'
        when {{ industry_code }} in ('56', '57', '59', '60', '61') then 'その他小売'
        when {{ industry_code }} = '75' then '宿泊'
        when {{ industry_code }} in ('83', '84') then '医療'
        when {{ industry_code }} = '85'
            and regexp_matches(coalesce({{ business_types }}, ''), '保育|児童館|子育て施設') then '教育'
        when {{ industry_code }} = '85' then '介護福祉'
        when {{ industry_code }} in ('81', '82') then '教育'
        when {{ industry_code }} = '80' then '娯楽'
        when {{ industry_code }} in ('62', '63', '64', '65', '66', '67') then '金融'
        when {{ industry_code }} in ('68', '69', '72', '74', '79', '95') then '生活サービス'
        when {{ industry_code }} in ('86', '97', '98') then '公共'
        else 'その他'
    end
{%- endmacro %}

{% macro category_groups() -%}
    ['飲食', '食料品小売', 'その他小売', '理美容', 'クリーニング', '自動車', '宿泊', '医療', '介護福祉', '教育', '娯楽',
     '金融', '生活サービス', '公共', 'その他']
{%- endmacro %}

{# places に載せる根拠の種類。publish_basis と evidence の値 #}
{% macro evidence_types() -%}
    ['registry', 'public_facility_list', 'official_store_list', 'map_data', 'user_report_verified']
{%- endmacro %}
