"""名称の値ごとの、突き合わせに使う正規化の列（pipelines/normalize.py の name_features）。都道府県ごとに計算する"""

from pipelines import lookup


def model(dbt, session):
    dbt.config(materialized="table")
    values = dbt.ref("int_name_value").order("pref_code").fetchall()
    cities = dbt.ref("stg_municipality").fetchall()
    stations = dbt.ref("stg_station_name").fetchall()
    return lookup.reader(lookup.NAME_SCHEMA, lookup.name_rows(values, cities, stations))
