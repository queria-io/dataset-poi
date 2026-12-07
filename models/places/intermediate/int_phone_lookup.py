"""電話番号の値ごとの、数字だけの 10〜11 桁（pipelines/normalize.py の phone_key）。phone_key_ward は市外局番の無い
8 桁の番号に 03 を足したもの（23 区の台帳）"""

from pipelines import lookup


def model(dbt, session):
    dbt.config(materialized="table")
    phones = [p for p, _ in dbt.ref("int_phone_value").fetchall() if p]
    return lookup.reader(lookup.PHONE_SCHEMA, lookup.phone_rows(phones))
