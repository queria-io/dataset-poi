{# 今の一覧に載っている店は、どれかの店に付く #}
select registry_id from {{ ref('int_registry') }}
where (source, source_id) not in (select (source, source_id) from {{ ref('place_source_ids') }})
