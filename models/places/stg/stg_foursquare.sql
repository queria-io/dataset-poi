{# foursquare.places.place のうち、位置が範囲の都道府県の外接矩形に入る行。店の実在の裏付け（int_place_foursquare）に使う。
   配布元が最後に確かめた日（date_refreshed）と閉店の日（date_closed）を読む #}

select
    f.fsq_place_id,
    f.name,
    f.tel,
    f.latitude,
    f.longitude,
    f.date_refreshed,
    f.date_closed,
    f.unresolved_flags,
    f.fsq_category_labels[1] as category_label
from foursquare.places.place as f
where {{ in_bboxes(poi_bboxes(), 'f.longitude', 'f.latitude') }}
