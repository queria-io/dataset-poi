{# 営業中の行の Overture の Web サイトを確かめた結果。1 行が Overture の行 1 つ。
   scripts/check_websites.py が reference/places/website_check.jsonl に URL ごとに書く。URL ごとに一番新しい結果を採り、
   1 つの行が複数の URL を持つときは、ok > domain_changed > not_found > error の順で一番よい結果をその行の状態にする。
   載せ先のページ（skipped）だけの行は状態を持たない。
   website_gone は、確かめた URL がどれも not_found で、どれもドメインが引けないかトップページ（パスが空か / か
   /index.html）が 404・410 のもの。店のページだけが消えた（サイトの作り替えで古いパスが 404 になる）ものは含めない。 #}

with checked as (
    select *
    from read_json(
        'reference/places/website_check.jsonl',
        format = 'newline_delimited',
        columns = {url: 'varchar', status: 'varchar', checked_at: 'timestamp', final_url: 'varchar', error: 'varchar'}
    )
    qualify row_number() over (partition by url order by checked_at desc) = 1
),

-- 一番新しい結果が skipped（載せ先のページ）の URL は使わない。並べ替えの前に落とすと古い結果が残る
latest as (
    select * from checked where status <> 'skipped'
),

site as (
    select id as overture_id, unnest(string_split(websites, ' ')) as url
    from {{ ref('int_overture') }}
    where websites is not null
)

select
    s.overture_id,
    arg_min(c.status, case c.status when 'ok' then 1 when 'domain_changed' then 2 when 'not_found' then 3 else 4 end)
        as website_status,
    max(c.checked_at) as website_checked_at,
    arg_min(c.final_url, struct_pack(r := case c.status when 'ok' then 1 when 'domain_changed' then 2 when 'not_found' then 3 else 4 end, u := c.final_url))
        as website_final_url,
    bool_and(
        c.status = 'not_found'
        and (c.error like 'dns:%' or regexp_matches(c.url, '^https?://[^/]+(/|/index\.html?)?$'))
    ) as website_gone
from site as s
join latest as c using (url)
group by s.overture_id
