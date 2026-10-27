{# Overture Maps places の東京都の行（overturemaps.places.place の prefecture_code = 13）に、
   産業分類（overturemaps.places.category）と正規化した名称・住所・電話番号の列を足したもの。
   name_* は name_ja（無ければ name）、alt_name_* は name から作る。 #}

select * from read_parquet('data/sources/overture.parquet')
