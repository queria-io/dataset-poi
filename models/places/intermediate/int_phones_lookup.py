"""Overture の phones（半角スペース区切り）ごとの、phone_key の並び（pipelines/normalize.py の phone_keys）"""

from pipelines import lookup


def model(dbt, session):
    dbt.config(materialized="table")
    phones = [p for _, p in dbt.ref("int_phone_value").fetchall() if p]
    return lookup.reader(lookup.PHONES_SCHEMA, lookup.phones_rows(phones))
