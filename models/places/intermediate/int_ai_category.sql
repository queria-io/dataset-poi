{# AI が付けた店の業種。scripts/ai_category.py が reference/places/ai_category.jsonl に 1 店 1 行で書く。
   店ごとに一番新しい判定を採る。対象は台帳の無い店と、台帳の業種が飲食店の店。
   分類（category_group）が決まらなかった行は使わない。 #}

select poi_id, category_group, industry_code, food_kind, model, judged_at
from read_json(
    'reference/places/ai_category.jsonl',
    format = 'newline_delimited',
    columns = {
        key: 'varchar',
        poi_id: 'varchar',
        model: 'varchar',
        prompt_version: 'varchar',
        category_group: 'varchar',
        industry_code: 'varchar',
        food_kind: 'varchar',
        judged_at: 'timestamp'
    }
)
where category_group is not null
qualify row_number() over (partition by poi_id order by judged_at desc) = 1
