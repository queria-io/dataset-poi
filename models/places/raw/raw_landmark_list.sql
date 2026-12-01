{# 店でない場所の公的な一覧（バス停・湖沼・指定緊急避難場所）。位置が範囲の都道府県の区市町村に入る行。湖沼は面の中の 1 点 #}

select * from read_parquet('data/sources/landmark_list.parquet')
