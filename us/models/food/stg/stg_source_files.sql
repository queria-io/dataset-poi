select file_name, url, page_url, sha256, bytes, media_type, retrieved_at, etag, last_modified
from {{ ref('raw_source_files') }}
