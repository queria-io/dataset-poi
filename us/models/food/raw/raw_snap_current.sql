{# SNAP の今の取扱店（pipelines/food.py がニューヨーク市・ロサンゼルス郡・サンフランシスコ市・キング郡の分だけを取得する） #}

select *
from read_json('data/food/snap_current.ndjson', format = 'newline_delimited', columns = {
    Record_ID: 'VARCHAR', Store_Name: 'VARCHAR', Store_Street_Address: 'VARCHAR', City: 'VARCHAR',
    State: 'VARCHAR', Zip_Code: 'VARCHAR', County: 'VARCHAR', Store_Type: 'VARCHAR',
    Latitude: 'DOUBLE', Longitude: 'DOUBLE'
})
