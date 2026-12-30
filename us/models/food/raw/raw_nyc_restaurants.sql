{# ニューヨーク市の飲食店の検査結果。1 行が 1 店の 1 つの違反（違反や検査の無い店も 1 行ある） #}

select *
from read_csv('data/food/nyc_restaurants.csv', all_varchar = true)
