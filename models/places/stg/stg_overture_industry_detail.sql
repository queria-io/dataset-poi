{# Overture の分類（taxonomy_primary）ごとの細分類。overturemaps の places.category のうち細分類の当たった行。
   basic_category の既定の行（taxonomy_primary が NULL）は、basic_category と同じ名前の taxonomy_primary に当てる #}

select distinct
    coalesce(taxonomy_primary, basic_category) as taxonomy_primary,
    industry_detail_code
from overturemaps.places.category
where industry_detail_code is not null
