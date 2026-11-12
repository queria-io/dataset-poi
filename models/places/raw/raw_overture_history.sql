{# Overture Maps の過去のリリースの範囲の都道府県の点に、正規化した名称の列を足したもの。
   pipelines/overture_history.py が配布元に残っている前のリリースから取る。 #}

select * from read_parquet('data/sources/overture_history.parquet')
