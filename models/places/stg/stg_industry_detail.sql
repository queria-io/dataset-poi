{# 日本標準産業分類（平成 25 年改定）の細分類の名前。令和 3 年経済センサス‐活動調査と同じ改定 #}

select code as industry_detail_code, name as industry_detail_name
from e_stat.code.industries
where revision = 2013 and level = 'detail'
