{# ニューヨーク州の食料品店の免許。1 行が 1 つの免許 #}

select *
from read_csv('data/food/ny_food_stores.csv', all_varchar = true)
