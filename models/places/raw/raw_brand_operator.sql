{# AllThePlaces のブランドの運営会社の法人番号（wikidata.items から引いたもの）。引き方は pipelines/sources.py の BRAND_OPERATOR にある。 #}

select * from read_parquet('data/sources/brand_operator.parquet')
