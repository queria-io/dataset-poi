{# place に載せなかった Overture の行。1 行が Overture の行 1 つで、載せなかった理由（exclude_reason）を持つ。
   範囲は place と同じ台帳のある区市町村で、台帳の店と対応の付かなかった行のうち除外の理由のあるもの。
   理由の決め方は int_overture_store と int_overture_disposition にある。
   - unattended: 人のいない設備（ATM・駐車場・コインロッカーなど）
   - no_industry: 分類から産業分類の中分類が決まらない
   - out_of_city: 住所の区市町村と位置の区市町村が食い違う
   - duplicate: 別の行と同じ店の重複。まとめ先の poi_id を duplicate_of に持つ
   - low_confidence: Overture のデータセットが確からしさが低いとした
   - closed_signal: Overture が閉店としているか、Web サイトが無くなっている #}

select
    d.poi_id,
    d.exclude_reason,
    d.duplicate_of,
    d.duplicate_rule,
    d.duplicate_distance_m,
    d.city_code,
    {{ local_government_code('d.city_code') }} as local_government_code,
    o.address_city_code,
    coalesce(o.name_ja, o.name) as name,
    o.address,
    o.latitude,
    o.longitude,
    split_part(o.phones, ' ', 1) as phone,
    o.websites,
    o.basic_category,
    d.industry_code,
    d.category_group,
    d.overture_id,
    d.overture_exclude_reason,
    o.confidence as overture_confidence,
    o.operating_status as overture_operating_status,
    o.source_licenses as overture_source_licenses,
    o.release as overture_release,
    w.website_status,
    a.alltheplaces_id,
    st_point(o.longitude, o.latitude) as geometry
from {{ ref('int_overture_disposition') }} as d
join {{ ref('raw_overture') }} as o on o.id = d.overture_id
left join {{ ref('int_website_check') }} as w using (overture_id)
left join {{ ref('int_alltheplaces_match') }} as a using (overture_id)
where d.exclude_reason is not null
order by st_hilbert(o.longitude, o.latitude, {'min_x': 138.9, 'min_y': 24.0, 'max_x': 154.0, 'max_y': 36.0}::box_2d)
