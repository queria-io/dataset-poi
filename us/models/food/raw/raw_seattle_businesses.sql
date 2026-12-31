{# シアトル市の有効な事業免許のうち、所在地が市内のもの。1 行が 1 つの免許。自宅や事務所も含む #}

select *
from read_csv('data/food/seattle_businesses.csv', all_varchar = true)
