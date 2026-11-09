{# opened_on は台帳の許可日から取るので、今日より後にも、最新の許可日より後にもならない #}
select poi_id, opened_on, permit_date_latest
from {{ ref('int_place_all') }}
where opened_on > current_date or opened_on > permit_date_latest
