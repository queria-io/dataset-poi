{# raw_landmark_list をそのまま渡すビュー #}

select * from {{ ref('raw_landmark_list') }}
