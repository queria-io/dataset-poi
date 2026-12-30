{# 一覧の 1 件は 1 行 #}
select source, source_id from {{ ref('establishments') }} group by all having count(*) > 1
