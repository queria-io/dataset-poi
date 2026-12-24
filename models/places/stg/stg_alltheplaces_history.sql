{# alltheplaces.places.place_history の施設ごとの、初めて実行に現れた日 #}

select place_id, min(valid_from)::date as first_seen_on
from alltheplaces.places.place_history
group by place_id
