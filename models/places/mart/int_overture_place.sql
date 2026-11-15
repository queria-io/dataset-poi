{# 突き合わせの相手にする Overture の行。人のいない設備（ATM・自動販売機・駐車場など）と、
   名前に ATM を含む点（コンビニの中の ATM が「セブン銀行ATM セブン-イレブン 〇〇店 共同出張所」の名前で、
   コンビニの分類で入っている）を外す。ATM は前後が英字でないときだけ見る（「mahatmarestaurant」「atmosphere」を残す）。
   is_host は、中にテナントや売店が入る施設（モール・百貨店・駅・病院・学校など）。名前が片方を含むだけで当てると、
   テナントの許可が建物の点に当たるので、屋号が同じときだけ当てる。
   cell_y / cell_x は約 200m 四方の格子。近くの組を格子の結合で作るのに使う。 #}

select
    *,
    coalesce(basic_category in (
        'shopping_mall', 'shopping_center', 'department_store', 'government_office', 'police_station',
        'fire_station', 'elementary_school', 'middle_school', 'high_school', 'college_university', 'hospital',
        'train_station', 'park', 'landmark_and_historical_building', 'social_or_community_service',
        'golf_course', 'country_club', 'sports_and_recreation_venue'
    ), false) as is_host,
    floor(latitude / 0.002)::int as cell_y,
    floor(longitude / 0.0025)::int as cell_x
from {{ ref('stg_overture') }}
where not is_unattended
  and coalesce(basic_category, '') not in ('atm', 'parking')
  and not regexp_matches(coalesce(alt_name_norm, ''), '(^|[^a-z])atm([^a-z]|$)|共同出張所|イーネット')
  and name_norm is not null
