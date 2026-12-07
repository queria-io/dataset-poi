{# 店ごとの日本標準産業分類の細分類（4 桁、平成 25 年改定）。int_place_industry_candidate の候補のうち、段（rank）の
   一番小さいものを採る。決め方の順は int_place_industry_candidate にある。 #}

select
    poi_id,
    arg_min(industry_detail_code, rank) as industry_detail_code,
    arg_min(source, rank) as industry_detail_source
from {{ ref('int_place_industry_candidate') }}
group by poi_id
