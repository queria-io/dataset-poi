"""住所の値ごとの、頭の区市町村名から読んだ区市町村コードと、突き合わせに使う正規化の列（pipelines/normalize.py の
address_features）。都道府県ごとに計算する"""

from pipelines import lookup


def model(dbt, session):
    dbt.config(materialized="table")
    values = dbt.ref("int_address_value").order("pref_code").fetchall()
    cities = dbt.ref("stg_municipality").fetchall()
    stations = dbt.ref("stg_station_name").fetchall()
    return lookup.reader(lookup.ADDRESS_SCHEMA, lookup.address_rows(values, cities, stations))
