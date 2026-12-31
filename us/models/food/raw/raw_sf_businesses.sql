{# サンフランシスコ市に登録された事業所のうち、閉店の届けが無く、飲食店か食料品店の許可を持つもの。1 行が 1 つの事業所 #}

select *
from read_csv('data/food/sf_businesses.csv', all_varchar = true)
