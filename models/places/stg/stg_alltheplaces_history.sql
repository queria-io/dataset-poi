{# alltheplaces.places.place_history の place_id ごとの、その施設が初めて実行に現れた日。
   place_id は同じ施設でも変わるので、facility_id でつないだ期間のうちいちばん早い日を採る #}

with facility as (
    select facility_id, min(valid_from)::date as first_seen_on
    from alltheplaces.places.place_history
    group by facility_id
)
select distinct h.place_id, f.first_seen_on
from alltheplaces.places.place_history as h
join facility as f using (facility_id)
