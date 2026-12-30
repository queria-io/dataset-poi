{# 2005 年からの SNAP の取扱店の履歴。全米 #}

select *
from read_csv('data/food/snap_history.csv', all_varchar = true)
