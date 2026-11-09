{# 台帳の店と対応の付いた Overture の行と、その店が place に載る poi_id。1 行が Overture の行 1 つ。
   電話番号・名称・ローマ字で付いた対応（int_registry_match）と AI の判定で付いた対応（int_ai_match）を合わせる。
   まとめた店（merged）は取った店の poi_id、期限切れの許可の店（expired）は closed の行の poi_id になる。 #}

with match as (
    select establishment_id, overture_id, role, merged_into from {{ ref('int_registry_match') }}
    union all by name
    select establishment_id, overture_id, role, merged_into from {{ ref('int_ai_match') }}
)

select
    m.overture_id,
    md5('registry:' || coalesce(m.merged_into, m.establishment_id)) as poi_id,
    m.role
from match as m
qualify row_number() over (partition by m.overture_id order by (m.role = 'matched') desc, m.establishment_id) = 1
