{# 範囲の都道府県の区市町村（政令指定都市の区を含む）。住所の頭から区市町村を読むのと、名称の語尾の地名を外すのに使う #}

select m.city_code, m.city_name, m.pref_code, p.prefecture
from {{ poi_municipality() }} as m
join {{ poi_prefecture() }} as p using (pref_code)
