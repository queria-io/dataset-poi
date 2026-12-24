{# foursquare.places.place のうち、位置が範囲の都道府県の外接矩形に入る行。店の実在の裏付け（int_place_foursquare）に使う。
   配布元に登録された日（created_date）・最後に確かめた日（refreshed_date）・閉店の日（closed_date）を読む #}

select
    f.fsq_place_id,
    f.name,
    f.phone as tel,
    f.latitude,
    f.longitude,
    f.created_date as date_created,
    f.refreshed_date as date_refreshed,
    f.closed_date as date_closed,
    f.unresolved_flags,
    f.fsq_category_labels[1] as category_label
from foursquare.places.place as f
where {{ in_bboxes(poi_bboxes(), 'f.longitude', 'f.latitude') }}
