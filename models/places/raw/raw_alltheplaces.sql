{# AllThePlaces（alltheplaces.places.place）のうち、位置が範囲の都道府県の本土の区市町村に入る行に、正規化した名称の列を足したもの。
   name_* はブランド名（無ければ name）、branch_name_* はブランド名と支店名をつないだものから作る。 #}

select * from read_parquet('data/sources/alltheplaces.parquet')
