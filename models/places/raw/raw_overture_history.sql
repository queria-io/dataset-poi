{# Overture Maps の過去のリリースの東京都の点に、正規化した名称の列を足したもの。
   pipelines/overture_history.py が配布元に残っている前のリリースから取る。 #}

select * from read_parquet('data/sources/overture_history.parquet')
