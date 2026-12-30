{# ロサンゼルス郡の飲食店と食料品店の許可。1 行が 1 つの許可で、1 つの施設に売り場ごとの許可が複数あることがある #}

select *
from read_json('data/food/la_food_facilities.ndjson', format = 'newline_delimited', columns = {
    FACILITY_ID: 'VARCHAR', FACILITY_NAME: 'VARCHAR', RECORD_ID: 'VARCHAR', PROGRAM_NAME: 'VARCHAR', PE_DESCRIPTION: 'VARCHAR',
    FACILITY_ADDRESS: 'VARCHAR', FACILITY_ZIP: 'VARCHAR', LATITUDE: 'DOUBLE', LONGITUDE: 'DOUBLE', OWNER_NAME: 'VARCHAR', layer_url: 'VARCHAR'
})
