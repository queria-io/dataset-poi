{# 取得したファイルの記録（pipelines/food.py が書く） #}

select *
from read_json('data/food/source_files.json', columns = {
    url: 'VARCHAR', page_url: 'VARCHAR', file_name: 'VARCHAR', sha256: 'VARCHAR', bytes: 'BIGINT',
    media_type: 'VARCHAR', retrieved_at: 'TIMESTAMPTZ', etag: 'VARCHAR', last_modified: 'VARCHAR'
})
