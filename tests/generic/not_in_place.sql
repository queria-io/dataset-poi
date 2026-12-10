{# excluded_places の行が places にも unverified_places にも載っていない（Overture の行はどれか 1 つに入る） #}
{% test not_in_place(model, column_name) %}
select {{ column_name }}
from {{ model }}
where {{ column_name }} in (select poi_id from {{ ref('int_place_all') }})
{% endtest %}
