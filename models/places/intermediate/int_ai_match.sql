{# AI の判定で付いた台帳の店と Overture の行の対応。int_registry_match と同じ列を持つ（role = matched、match_rule = ai）。
   判定の結果は scripts/ai_judge.py が reference/places/ai_judgment.jsonl に 1 店 1 行で書く。店ごとに一番新しい判定を採り、
   選ばれた Overture の行が今の match_candidate にもその店の候補として残っているものだけを使う。
   材料が変わって候補が入れ替わった店は、判定し直すまで使わない。
   1 つの Overture の行を複数の店が選んだら、近い方の店が取る。 #}

with judgment as (
    select *
    from read_json(
        'reference/places/ai_judgment.jsonl',
        format = 'newline_delimited',
        columns = {
            key: 'varchar',
            registry_poi_id: 'varchar',
            model: 'varchar',
            prompt_version: 'varchar',
            candidates: 'varchar[]',
            match_overture_id: 'varchar',
            judged_at: 'timestamp'
        }
    )
    qualify row_number() over (partition by registry_poi_id order by judged_at desc) = 1
),

picked as (
    select c.registry_poi_id, c.overture_id, c.distance_m
    from judgment as j
    join {{ ref('match_candidate') }} as c
        on c.registry_poi_id = j.registry_poi_id and c.overture_id = j.match_overture_id
)

select
    r.establishment_id,
    p.overture_id,
    'matched' as role,
    null as merged_into,
    'ai' as match_rule,
    p.distance_m
from picked as p
join {{ ref('int_registry_establishment') }} as r on md5('registry:' || r.establishment_id) = p.registry_poi_id
qualify row_number() over (partition by p.overture_id order by p.distance_m, p.registry_poi_id) = 1
