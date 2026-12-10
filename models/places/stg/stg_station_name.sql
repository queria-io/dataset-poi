{# 都道府県ごとの、名称から外す駅名（国土数値情報の駅）。範囲の都道府県の区域の外接矩形を、境をまたぐ駅名が店名に入る
   隣県の縁まで 0.1 度広げた範囲の駅（東京都は本土と隣県の縁の矩形）。ほかの都道府県の駅名（大阪の「本町」）を
   東京の店名から外さないよう、都道府県ごとに分ける #}

{% set boxes = poi_bboxes(margin=0.1, mainland=true) %}

with box(pref_code, xmin, ymin, xmax, ymax) as (
    {%- if boxes %}
    values {% for pref, b in boxes.items() %}{{ ', ' if not loop.first }}('{{ pref }}', {{ b[0] }}, {{ b[1] }}, {{ b[2] }}, {{ b[3] }}){% endfor %}
    {%- else %}
    select null::varchar, null::double, null::double, null::double, null::double limit 0
    {%- endif %}
),
station as (
    select distinct station_name, st_x(st_centroid(geometry)) as x, st_y(st_centroid(geometry)) as y
    from nlftp.railway.stations
    where station_name is not null
)
select distinct b.pref_code, s.station_name
from station as s
join box as b on s.x between b.xmin and b.xmax and s.y between b.ymin and b.ymax
