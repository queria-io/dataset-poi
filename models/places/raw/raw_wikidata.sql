{# Wikidata の項目のうち、座標と日本語の名前のある範囲の区市町村の項目（pipelines/sources.py の WIKIDATA） #}

select * from read_parquet('data/sources/wikidata.parquet')
