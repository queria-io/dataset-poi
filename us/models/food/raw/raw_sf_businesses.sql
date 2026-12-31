{# サンフランシスコ市に登録された事業所のうち、閉店の届けが無いもの。1 行が 1 つの事業所。自宅や事務所も含む #}

select *
from read_csv('data/food/sf_businesses.csv', all_varchar = true)
