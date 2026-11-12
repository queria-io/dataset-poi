{# 範囲の都道府県の食品営業許可・届出。1 行が許可・届出 1 件。pipelines/sources.py が 23 区と東京都以外は
   japan_facilities.food.permit、多摩・島しょは metro_tokyo.hokenjo.food_establishment から読み、名称・住所・電話番号を正規化した列を足したもの。 #}

select * from read_parquet('data/sources/registry.parquet')
