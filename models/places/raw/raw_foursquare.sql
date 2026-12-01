{# Foursquare OS Places（foursquare.places.place）の範囲の都道府県の外接矩形に入る行。取り方は pipelines/sources.py にある。 #}

select * from read_parquet('data/sources/foursquare.parquet')
