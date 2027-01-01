---
$schema: https://fdl.queria.io/schemas/table/v1.json
table: places.places
title:
  ja: 店・施設
  en: Shops and facilities
description:
  ja: '1 行が 1 店・施設です。台帳・公的な一覧・公式の店舗一覧・地図データ（Overture Maps）のどれかに載っている店・施設を収録します。


    - 今も営業していることは保証しません。どの行も出典の時点の情報で、実際の営業の状況と合わないことがあります

    - 根拠の種類（`publish_basis`・`evidence`）と古さ（`permit_age_years`）で絞れます。地図データだけが根拠の行（`publish_basis`
    が `map_data`）は、台帳や一覧で営業を確認しておらず、ほかの行より閉店した店が混じりやすくなります

    - 誤りは queria.io のこのデータセットのページから通報できます


    根拠と状態（`status`）の区分、収録の範囲は、このテーブルのガイドにあります。'
  en: 'One row per shop or facility. The table includes shops and facilities that
    appear in a registry, a public facility list, an official store list, or map data
    (Overture Maps).


    - Rows do not guarantee that a shop is still open. Every row is information as
    of its source date and may differ from the actual business status

    - You can filter by the type of evidence (`publish_basis`, `evidence`) and by
    age (`permit_age_years`). Rows supported only by map data (`publish_basis` is
    `map_data`) have not been confirmed as operating by a registry or list, and are
    more likely than other rows to include closed shops

    - Errors can be reported from this dataset''s page on queria.io


    The kinds of evidence and status (`status`) and the coverage are in the guide
    for this table.'
topics:
- POI
- 店舗
- 飲食店
- 営業許可
- 名寄せ
columns:
- name: poi_id
  title: ID
  description:
    ja: この表の中で一意の ID。台帳・一覧の店は名称と住所から、official_store・map_only の行は Overture の ID（Overture
      の行の無い official_store は AllThePlaces の ID）から作る
    en: ID unique within this table. For stores from ledgers and lists, created from
      the name and address; for official_store and map_only rows, from the Overture
      ID (the AllThePlaces ID for official_store with no Overture row)
- name: status
  title:
    ja: 状態
    en: Status
  description: confirmed / registry_only / closed / official_store / map_only
  dimension: categorical
- name: evidence
  title:
    ja: 根拠
    en: Basis
  description:
    ja: この行が台帳・一覧・公式の店舗に載っているという根拠の種類の一覧。営業中であることの保証ではない。closed の行は、期限切れの許可という台帳の根拠を持つ。registry（食品・環境衛生の台帳）/
      public_facility_list（公的な施設一覧）/ official_store_list（AllThePlaces の公式の店舗）/ map_data（台帳・一覧・AllThePlaces
      に無い Overture の行）。利用者の報告を確認したもの（user_report_verified）を足す予定
    en: List of types of evidence that this row is listed in a ledger, list, or official
      store list. Not a guarantee that it is operating. closed rows have the ledger
      evidence of an expired license. registry (food and environmental health ledgers)
      / public_facility_list (public facility lists) / official_store_list (official
      stores from AllThePlaces) / map_data (Overture rows not in ledgers, lists, or
      AllThePlaces). Confirmed user reports (user_report_verified) are planned to
      be added
- name: publish_basis
  title:
    ja: 載せた根拠
    en: Basis for inclusion
  description:
    ja: evidence の先頭。registry > public_facility_list > official_store_list > map_data
      の順
    en: First item of evidence. In the order registry > public_facility_list > official_store_list
      > map_data
- name: is_registry_replaced
  title:
    ja: 同じ区画が別の店に替わった
    en: The same block was taken over by another store
  description:
    ja: 同じ区画（建物名と号室か階まで同じ住所）に、この店の最新の許可日より後に別の店の新規の許可・届出が出た。閉店した見込みが高いので台帳を根拠に数えず、ほかの根拠が無ければ
      places.unverified_places に入る。この表では、公的な一覧か AllThePlaces の根拠がある行だけが真になる
    en: After this shop's latest permit date, a new permit or notification for a different
      shop appeared at the same unit (same address down to building name and room
      number or floor). Because it has likely closed, the ledger is not counted as
      evidence, and without other evidence it goes into places.unverified_places.
      In this table, true only for rows with evidence from an official list or AllThePlaces
- name: registry_replaced_date
  title:
    ja: 別の店の許可日
    en: Permit date of another store
  description:
    ja: is_registry_replaced の別の店の最初の許可日
    en: First permit date of the other store in is_registry_replaced
- name: permit_age_years
  title:
    ja: 許可からの年数
    en: Years since permit
  description:
    ja: 台帳の最新の許可日・確認日から今日までの年数。都の食品の台帳の「更新」の行は当初の許可日で、環境衛生の台帳は開設のときの確認日なので、長く続く店ほど大きい。公開から外す理由には使わない
    en: Number of years from the latest permit date or confirmation date in the register
      to today. "更新" (renewal) rows in the Tokyo Metropolitan food register have the
      original permit date, and the environmental health register has the confirmation
      date at opening, so the longer a shop has continued, the larger the value. Not
      used as a reason to exclude from publication
- name: is_open
  title:
    ja: 営業中とみなすか
    en: Whether regarded as operating
  description:
    ja: status が confirmed・registry_only・official_store なら真、closed なら偽、map_only は
      NULL。出典の時点の状態で、今の営業を保証しない。台帳の一覧が作られた後に許可の期限が来た店は、更新したかどうかが一覧から分からないので、地図データに載っていて閉店の手がかりが無ければ真にする（permit_expire_date
      が過去の日付になる）
    en: True if status is confirmed, registry_only, or official_store, false if closed,
      and NULL for map_only. This is the state as of the sources and does not guarantee
      that the place is open now. For stores whose permit expired after the registry
      list was created, the list does not show whether the permit was renewed, so
      the value is true if the store is in the map data and there is no sign of closure
      (permit_expire_date is then a past date)
- name: city_code
  title:
    ja: 市区町村コード
    en: Municipality code
  description:
    ja: 5 桁（検査数字なし）。台帳・一覧の店はその所在地の、official_store・map_only の行は Overture か AllThePlaces
      の位置の市区町村
    en: 5 digits (without check digit). For shops in registers and lists, the municipality
      of their address; for official_store and map_only rows, that of the Overture
      or AllThePlaces position
  entity: jp.city
- name: local_government_code
  title:
    ja: 全国地方公共団体コード
    en: Local government code
  description:
    ja: 6 桁（検査数字つき）。city_code に検査数字を付けたもの
    en: 6 digits (with check digit). city_code with a check digit added
  entity: jp.city
- name: city_registry_kinds
  title:
    ja: 区市町村の台帳
    en: Municipal register
  description:
    ja: この行の区市町村を管轄する保健所の台帳として突き合わせに使った種類（food は食品の営業許可・届出、sanitation は理容所・美容所・クリーニング所・旅館）。NULL
      の区市町村は台帳が無く、飲食店などは公式の店舗一覧（AllThePlaces）と地図データ（Overture Maps）だけで載せている。都道府県の台帳は、保健所設置市・特別区（独自の保健所を持つ市と東京
      23 区）には数えない。台帳で営業を確認した店に絞るときは、この列が NULL でない区市町村を使う
    en: Type of public health center ledger used for matching, for the municipality
      or special ward of this row (food is food business licenses and notifications,
      sanitation is barbershops, beauty salons, laundries, and inns). Municipalities
      and special wards with NULL have no ledger, and restaurants and the like are
      listed only from official store lists (AllThePlaces) and map data (Overture
      Maps). Prefecture ledgers are not counted for cities with public health centers
      or special wards (cities with their own public health center and the 23 wards
      of Tokyo). To narrow to stores whose operation was confirmed by a ledger, use
      municipalities and special wards where this column is not NULL
- name: city_food_registry_as_of_date
  title:
    ja: 食品の台帳の時点
    en: Food register as-of date
  description:
    ja: この行の区市町村の食品の営業許可台帳が、いつの時点の一覧か。一覧の名前に年月日が無い一覧では、一覧の中で最も新しい許可日（許可日が無ければ最も早い有効期限）で表すので、実際の時点と数か月ずれることがある。この日付より後に開いた店は台帳に載っていないので、registry_unlisted
      が true でも、台帳に無いことは店が無いことを意味しない。NULL は、食品の台帳を読んでいない区市町村か、時点の分からない台帳
    en: The date the food business permit register of this row's municipality represents.
      For lists whose name does not state a date, this is the latest permit date in
      the list (or the earliest expiry date when the list has no permit dates), so
      it can differ from the actual date by a few months. Shops opened after this
      date are not in the register, so a registry_unlisted value of true does not
      mean the shop does not exist. NULL means that no food register was read for
      the municipality or that its date is unknown
- name: name
  title:
    ja: 名称
    en: Name
  description:
    ja: 台帳・一覧の名称。台帳・一覧に無い行で公式の店舗一覧（AllThePlaces）と対応したものは、一覧のブランドと支店名。それ以外は Overture
      の名称（日本語があればそれ）
    en: Name in the register or list. For rows not in a register or list that were
      matched to an official store list (AllThePlaces), the brand and branch name
      in the list. Otherwise the Overture name (Japanese if available)
- name: name_romanized
  title:
    ja: 名称（ローマ字）
    en: Name (romanized)
  description:
    ja: 名称から法人格・記号・空白と語尾の駅名を外し、ヘボン式のローマ字にしたもの。長音の表記の違いを区別しないので、表示ではなく検索に使う
    en: Name with legal entity type, symbols, spaces, and the trailing station name
      removed, converted to Hepburn romanization. Differences in long vowel spelling
      are not distinguished, so use it for search, not display
- name: full_address
  title:
    ja: 住所
    en: Address
  description:
    ja: 台帳の所在地。台帳に無い行は Overture の住所
    en: Address in the register. For rows not in the register, the Overture address
- name: building
  title:
    ja: 建物名
    en: Building name
  description:
    ja: 環境衛生の台帳の建物名。ほかの台帳と Overture の行は NULL
    en: Building name in the environmental health register. NULL for rows from other
      registers and Overture
- name: latitude
  title:
    ja: 緯度
    en: Latitude
- name: longitude
  title:
    ja: 経度
    en: Longitude
- name: location_source
  title:
    ja: 位置の出典
    en: Source of position
  description:
    ja: overture（Overture の位置）/ registry（台帳の座標）/ alltheplaces（公式の店舗一覧の位置）。Overture
      > 台帳 > 公式の店舗一覧 の順に採る
    en: overture (Overture location) / registry (register coordinates) / alltheplaces
      (location in the official store list). Adopted in the order Overture > register
      > official store list
- name: phone
  title:
    ja: 電話番号
    en: Phone number
  description:
    ja: 台帳の電話番号。台帳に無ければ Overture の 1 件目
    en: Phone number in the register. If not in the register, the first one in Overture
- name: websites
  title:
    ja: Web サイト
    en: Website
  description:
    ja: Overture の Web サイト。複数ある場合は半角スペース区切り
    en: Overture website. Separated by a half-width space when there are several
- name: basic_category
  title:
    ja: Overture の基本カテゴリ
    en: Overture basic category
  dimension: categorical
- name: industry_code
  title:
    ja: 産業分類（中分類）
    en: Industry classification (major group)
  description:
    ja: 日本標準産業分類の中分類（2 桁）。台帳・一覧の店は業種から決めたもの（旅館 75、理容所・美容所・クリーニング所 78、学校・幼稚園 81、病院・診療所・歯科診療所・助産所
      83、介護サービス事業所・保育所・児童館 85、薬局 60、飲食店営業 76、弁当屋・仕出し屋 77、コンビニ・スーパー・そうざい店・食料品の販売業・菓子製造業
      58）。食品の許可から決まる業種（09・58・76・77）の店のうち、Overture の基本カテゴリ（basic_category）が宿泊施設・学校・病院・老人ホーム・博物館・動物園・競技場・ゴルフ場・映画館・役所・寺社などの場所は、Overture
      の分類から当てたもの。台帳・一覧から決まらなければ、対応の付いた公式の店舗一覧（AllThePlaces）の店の分類から当てたもの、それも無ければ Overture
      の分類から当てたもの（overture_industry_code）。76 になった店のうち、名称が持ち帰り弁当・宅配ピザ・配食のチェーンか業態（弁当・仕出し・デリバリー・テイクアウト・宅配など）を書いた店は
      77。決まらなければ NULL
    en: Japan Standard Industrial Classification intermediate group (2 digits). For
      shops in registers and lists, determined from the business type ("旅館" (inns)
      75, "理容所・美容所・クリーニング所" (barbershops, beauty salons, dry cleaners) 78, "学校・幼稚園"
      (schools, kindergartens) 81, "病院・診療所・歯科診療所・助産所" (hospitals, clinics, dental
      clinics, midwifery centers) 83, "介護サービス事業所・保育所・児童館" (care service establishments,
      nursery schools, children's halls) 85, "薬局" (pharmacies) 60, "飲食店営業" (restaurant
      business) 76, "弁当屋・仕出し屋" (bento shops, caterers) 77, "コンビニ・スーパー・そうざい店・食料品の販売業・菓子製造業"
      (convenience stores, supermarkets, delicatessens, food retail, confectionery
      manufacturing) 58). For shops with industries determined from food permits (09,
      58, 76, 77), places whose Overture basic category (basic_category) is accommodation,
      school, hospital, nursing home, museum, zoo, stadium, golf course, movie theater,
      government office, temple or shrine, etc. are assigned from the Overture classification.
      If not determined from registers or lists, assigned from the classification
      of the matched shop in official store lists (AllThePlaces), and failing that,
      from the Overture classification (overture_industry_code). Among shops classified
      as 76, those that are take-out bento, pizza delivery or meal delivery chains,
      or whose names state such a business format ("弁当" (bento), "仕出し" (catering),
      "デリバリー" (delivery), "テイクアウト" (take-out), "宅配" (home delivery), etc.) are 77.
      NULL if not determined
  dimension: categorical
- name: industry_code_source
  title:
    ja: 産業分類の出典
    en: Source of industry classification
  description:
    ja: registry（台帳・一覧の業種）/ overture（Overture の分類）/ rule（non_restaurant_kind の規則か、台帳の食品の販売業の届出から
      58 になったドラッグストアのチェーンを 60 にする規則、コンビニのチェーンを 58 にする規則、持ち帰り・配達の店を 77 にする規則で決めた）/
      alltheplaces（公式の店舗一覧の分類から当てた）
    en: registry (industry in the register or list) / overture (Overture category)
      / rule (decided by the non_restaurant_kind rules, or the rule that changes drugstore
      chains that became 58 from food sales notifications in the register to 60, the
      rule that sets convenience store chains to 58, and the rule that sets takeout
      and delivery shops to 77) / alltheplaces (assigned from the category of the
      official store list)
- name: non_restaurant_kind
  title:
    ja: 飲食店でない飲食店営業
    en: Restaurant business licenses that are not restaurants
  description:
    ja: 飲食店営業の許可を持つが、客が食事に来る店ではないもの。karaoke（カラオケ。産業分類を 80 娯楽業にする）/ facility_canteen（作業所・大学・事業所・病院・工場などの施設の中の食堂と、学校・保育所・介護施設などの給食室。産業分類を
      NULL、分類を「その他」にする）/ food_truck（キッチンカー・移動販売。産業分類を NULL、分類を「その他」にする）
    en: Places that hold a restaurant business permit but are not stores that customers
      visit for meals. karaoke (karaoke; the industry classification is set to 80
      Amusement and recreation services) / facility_canteen (canteens inside facilities
      such as workshops, universities, offices, hospitals, and factories, and kitchens
      that provide meals at schools, nursery schools, care facilities, and so on;
      the industry classification is set to NULL and the category to "その他" (other))
      / food_truck (food trucks and mobile vendors; the industry classification is
      set to NULL and the category to "その他" (other))
  dimension: categorical
- name: category_group
  title:
    ja: 分類
    en: Classification
  description:
    ja: 地図で絞り込むための分類。飲食 / 食料品小売 / その他小売 / 理美容 / クリーニング / 自動車 / 宿泊 / 医療 / 介護福祉 / 教育
      / 娯楽 / 金融 / 生活サービス / 公共 / その他。industry_code から決め、78 は台帳の業種か Overture の分類でクリーニングと理美容に、59・60
      の自動車の販売とガソリンスタンドと 89 を自動車に、85 の保育所・児童館・子育て施設を教育に、医療情報ネットの薬局（60）を医療に分ける。区市町村の公共施設一覧の施設は公共。industry_code
      が NULL の行は NULL
    en: Category for filtering on a map. "飲食" (food service) / "食料品小売" (food retail)
      / "その他小売" (other retail) / "理美容" (barber and beauty) / "クリーニング" (dry cleaning)
      / "自動車" (automobiles) / "宿泊" (accommodation) / "医療" (medical) / "介護福祉" (nursing
      care and welfare) / "教育" (education) / "娯楽" (entertainment) / "金融" (finance)
      / "生活サービス" (personal services) / "公共" (public) / "その他" (other). Determined from
      industry_code; 78 is split into dry cleaning and barber and beauty by the ledger's
      business type or the Overture category, automobile sales and gas stations in
      59 and 60 and also 89 go to automobiles, nursery schools, children's halls,
      and child-rearing facilities in 85 go to education, and Medical Information
      Net pharmacies (60) go to medical. Facilities in ward and municipal public facility
      lists are public. NULL for rows where industry_code is NULL
  dimension: categorical
- name: overture_industry_code
  title:
    ja: Overture の産業分類（中分類）
    en: Overture industry classification (major group)
  description:
    ja: Overture の分類から当てた日本標準産業分類の中分類（2 桁）。overturemaps.places.categories による
    en: Major group (2 digits) of the Japan Standard Industrial Classification assigned
      from the Overture classification. Based on overturemaps.places.categories
- name: registry_kinds
  title:
    ja: 台帳の種類
    en: Register type
  description:
    ja: food（食品の営業許可・届出）/ sanitation（環境衛生の台帳）/ facility_list（公的な施設一覧）。複数にある店は「, 」区切り
    en: food (food business permits and notifications) / sanitation (environmental
      sanitation register) / facility_list (public facility lists). Stores in more
      than one are delimited by ", "
- name: permit_application_types
  title:
    ja: 許可の申請の種類
    en: Type of permit application
  description:
    ja: 都の食品の台帳の「新規」「更新」。複数あるときは「 / 」区切り。届出と、申請の種類の無い台帳は NULL
    en: '"新規" (new) or "更新" (renewal) in the Tokyo food business registry. Separated
      by " / " when there are several. NULL for notifications and registries without
      an application type'
- name: opened_date
  title:
    ja: 開業日
    en: Business opening date
  description:
    ja: 店を今の営業者が開けた日とみなせる日。都の食品の台帳の新規の許可日（営業者が替わったときも新規の許可になる）と、環境衛生の台帳の確認・許可日のうち一番古いもの。2021-06-01
      以降の新規の許可日は、法改正のあとの許可の取り直しと区別できないので使わない。更新の許可を持つ店は新規の許可日が台帳に残っていないので NULL。23
      区の食品の台帳は申請の種類が無いので NULL
    en: Date that can be regarded as when the current operator opened the shop. The
      oldest of the new permit date in the Tokyo Metropolitan food ledger (a change
      of operator also results in a new permit) and the confirmation or permit date
      in the environmental health ledger. New permit dates on or after 2021-06-01
      are not used because they cannot be distinguished from permit re-acquisition
      after the law amendment. NULL for shops with renewal permits, as the new permit
      date does not remain in the ledger. NULL for the food ledger of the 23 wards,
      which has no application type
- name: opened_date_basis
  title:
    ja: 開業日の根拠
    en: Basis for business opening date
  description:
    ja: food_permit_new（都の食品の台帳の新規の許可日）/ sanitation_permit（環境衛生の台帳の確認日・許可日）
    en: food_permit_new (new permit date in the Tokyo food register) / sanitation_permit
      (confirmation date or permit date in the environmental sanitation register)
- name: business_types
  title:
    ja: 許可の業種
    en: Permitted industry
  description:
    ja: 台帳の業種。1 店が複数の許可を持つときは「 / 」区切り
    en: Business type in the register. Separated by " / " when one shop has multiple
      permits
- name: permit_count
  title:
    ja: 許可の数
    en: Number of permits
  description:
    ja: この店にまとめた台帳の許可の数
    en: Number of ledger licenses merged into this store
- name: permit_date_latest
  title:
    ja: 最新の許可日
    en: Latest permit date
  description:
    ja: 許可日（届出は届出日）のうち最も新しいもの。台帳に許可日の無い区市町村は NULL
    en: Latest of the permit dates (notification date for notifications). NULL for
      municipalities whose registries have no permit date
- name: permit_expire_date
  title:
    ja: 有効期限
    en: Expiration date
  description:
    ja: 許可の有効期限のうち最も遅いもの。台帳の一覧が古いと、営業中とみなす店（is_open が真）でも過去の日付になる。台帳に有効期限の無い区市町村（世田谷区・品川区・多摩・島しょ）は
      NULL
    en: Latest of the permit expiration dates. When the registry list is old, this
      can be a past date even for stores regarded as open (is_open is true). NULL
      for municipalities whose registry has no expiration dates (Setagaya City, Shinagawa
      City, the Tama area, and the islands)
- name: permit_closed_date
  title:
    ja: 廃業の届出の日
    en: Date of notification of business discontinuation
  description:
    ja: 食品衛生申請等システムの廃業年月日か、自治体の食品の台帳の廃業日。廃業の日を載せている同じ台帳に有効な許可が残る店、食品以外の台帳・一覧に有効な行がある店、廃業の日以後の許可日がある店は
      NULL。廃業の届出は移転や営業者の変更でも出るので、店が閉まったことの確認ではない。食品衛生申請等システムの廃業は 2026 年 10 月分から。自治体の台帳は廃業日を載せているもの（渋谷区など）だけ
    en: Closing date in the Food Sanitation Application System or in a municipal food
      register. NULL for stores that still have a valid permit in a register that
      records closing dates, stores that have a valid row in a non-food registry or
      list, and stores with a permit date on or after the closure date. Closure notifications
      are also filed for relocation or change of operator, so this is not confirmation
      that the store has closed. Closures in the Food Sanitation Application System
      start from October 2026. Municipal registers are included only where they record
      closing dates (such as Shibuya City)
- name: registry_sources
  title:
    ja: 台帳の出典
    en: Register source
  description:
    ja: 台帳の取得元。複数あるときは「 / 」区切り
    en: Source of the register. Separated by " / " when there are multiple
- name: registry_license_ids
  title:
    ja: 台帳のライセンス
    en: Register license
- name: overture_id
  title:
    ja: Overture の GERS ID
    en: Overture GERS ID
  description:
    ja: 対応の付いた Overture の行の ID（overturemaps.places.place の id）。この表の中で一意
    en: ID of the matched Overture row (id of overturemaps.places.place). Unique within
      this table
- name: overture_name
  title:
    ja: Overture の名称
    en: Overture name
- name: overture_confidence
  title:
    ja: Overture の確からしさ
    en: Overture confidence
  description:
    ja: その施設が実在する確からしさを Overture が 0〜1 で推定した値
    en: Overture's estimate, from 0 to 1, of the likelihood that the facility actually
      exists
- name: overture_operating_status
  title:
    ja: Overture の営業状態
    en: Overture operating status
  description:
    ja: open / permanently_closed / temporarily_closed。ほとんどの行で NULL
    en: open / permanently_closed / temporarily_closed. NULL in most rows
- name: overture_source_licenses
  title:
    ja: Overture のライセンス
    en: Overture license
  description:
    ja: Overture の行に適用されるライセンス。「, 」区切り。Apache-2.0 を含む行は Foursquare 由来で、データセットの説明にある
      NOTICE が適用される
    en: License applied to the Overture row. Separated by ', '. Rows containing Apache-2.0
      derive from Foursquare, and the NOTICE in the dataset description applies
- name: overture_release
  title:
    ja: Overture のリリース
    en: Overture release
- name: overture_last_seen_release
  title:
    ja: Overture で最後に見えたリリース
    en: Last Overture release where seen
  description:
    ja: 対応する Overture の点があれば最新のリリース。点が無く、同じ店に見える点が前のリリースにあって最新で消えていれば、その点が最後に見えたリリース。Overture
      は配布元に直近 2 か月ほどのリリースしか残さないので、遡れるのはそこまで
    en: The latest release if there is a corresponding Overture point. If there is
      no point, and a point that appears to be the same shop existed in an earlier
      release and has disappeared from the latest, the release in which that point
      was last seen. Overture keeps only about the last 2 months of releases at the
      distributor, so it can be traced back only that far
- name: website_status
  title:
    ja: Web サイトの状態
    en: Website status
  description:
    ja: Overture の Web サイトを確認した結果。ok（開く）/ domain_changed（別のドメインに飛ばされる）/ not_found（404・410
      か、ドメインが解決できない）/ error（タイムアウト・5xx・403 など、判定できない）。口コミ・予約・SNS など載せ先のページだけの行と、確認していない行は
      NULL。確認するのは confirmed の行と、scripts/check_websites.py に --cities で渡した区市町村の、台帳・一覧と対応の付かない
      Overture の行
    en: Result of checking the Overture website. ok (opens) / domain_changed (redirected
      to another domain) / not_found (404 or 410, or the domain cannot be resolved)
      / error (cannot be judged, such as timeout, 5xx or 403). NULL for rows that
      have only pages on listing sites such as reviews, reservations and SNS, and
      for unchecked rows. Checked rows are confirmed rows and Overture rows not matched
      to registers or lists in the municipalities passed to scripts/check_websites.py
      with --cities
- name: website_checked_at
  title:
    ja: Web サイトを確認した日時
    en: Website check date and time
- name: website_final_url
  title:
    ja: Web サイトのリダイレクト先
    en: Website redirect destination
- name: closure_signal
  title:
    ja: 閉店の手がかり
    en: Clues of closure
  description:
    ja: 立った手がかりを「, 」区切りで持つ。overture_dropped（同じ店に見える Overture の点が最新のリリースから消えた）/ website_not_found（Web
      サイトが 404・410 か、ドメインが解決できない）/ registry_dropped（前のビルドで対応していた台帳の店が、今の台帳に無いか有効でなくなった）/
      permit_closed（台帳に廃業日がある。permit_closed_date がその日）。手がかりが立っても status は変えない。domain_changed
      はブランドやドメインの移行でも立つので手がかりにしない
    en: Holds the signals that were raised, separated by ", ". overture_dropped (the
      Overture point that appears to be the same store disappeared from the latest
      release) / website_not_found (the website returns 404 or 410, or the domain
      cannot be resolved) / registry_dropped (the registry store matched in the previous
      build is no longer in the current registry or is no longer valid) / permit_closed
      (a register records a closing date; permit_closed_date is that date). status
      is not changed even when a signal is raised. domain_changed is also raised by
      brand or domain migration, so it is not used as a signal
- name: alltheplaces_id
  title:
    ja: AllThePlaces の ID
    en: AllThePlaces ID
  description:
    ja: Overture の行と同じ店とみなした AllThePlaces の店（alltheplaces.places.place の place_id）。各社の公式サイトの店舗検索に載っている店
    en: AllThePlaces shop regarded as the same shop as the Overture row (place_id
      of alltheplaces.places.place). A shop listed in the store search of each company's
      official site
- name: alltheplaces_brand
  title:
    ja: AllThePlaces のブランド
    en: AllThePlaces brand
- name: brand_wikidata
  title:
    ja: ブランドの Wikidata ID
    en: Brand Wikidata ID
  description:
    ja: 対応の付いた AllThePlaces の店のブランドの Wikidata の項目（QID）。AllThePlaces の店と対応が付かなければ NULL
    en: Wikidata item (QID) of the brand of the matched AllThePlaces shop. NULL if
      no AllThePlaces shop is matched
- name: operator_legal_entity_number
  title:
    ja: 運営会社の法人番号
    en: Corporate number of operating company
  description:
    ja: 店・施設を運営する法人の法人番号。決め方は operator_legal_entity_source にある。brand はブランドの Wikidata
      の項目から、法人番号（P3225）を持つ項目をたどって決めた法人番号（ブランドの項目そのもの・運営者（P137）・所有者（P127）・親組織（P749）・そのブランドを持つ項目（P1716・P1830）の順に探し、1
      つに決まるときだけ入る）。フランチャイズの店では、店を営む加盟店ではなく本部の会社になる。registry は許可・届出の申請者か、介護・障害福祉の事業所を運営する法人の法人番号（有効な行の法人番号が
      1 つに決まるときだけ入る）。建物の所有者やチェーンの本部とは違うことがある。個人が営む店と、法人番号の無い一覧の店は NULL
    en: Corporate number of the corporation that operates the store or facility. How
      it was determined is in operator_legal_entity_source. brand means the corporate
      number was determined by following the brand's Wikidata item to an item that
      has a corporate number (P3225) (searched in the order of the brand item itself,
      operator (P137), owner (P127), parent organization (P749), and items that have
      the brand (P1716, P1830); filled only when it is uniquely determined). For franchise
      stores, this is the headquarters company, not the franchisee that runs the store.
      registry means the corporate number of the applicant for the permit or notification,
      or of the corporation that operates the long-term care or disability welfare
      establishment (filled only when the corporate number in the valid rows is uniquely
      determined). It may differ from the owner of the building or the headquarters
      of the chain. NULL for stores run by individuals and stores in lists without
      corporate numbers
  entity: jp.legal_entity
- name: operator_legal_entity_source
  title:
    ja: 運営会社の法人番号の決め方
    en: How the operator's corporate number was determined
  description:
    ja: brand（ブランドの Wikidata の項目からたどった会社）/ registry（食品衛生申請等システムの許可・届出の申請者、介護サービス事業所・障害福祉サービス等事業所を運営する法人）。両方あるときは
      brand。法人番号の無い行は NULL
    en: brand (company found by following the brand's Wikidata item) / registry (applicant
      for the permit or notification in the Food Sanitation Application System, or
      the corporation that operates the long-term care service establishment or the
      disability welfare service establishment). brand when both exist. NULL for rows
      without a corporate number
  dimension: categorical
- name: operator_wikidata
  title:
    ja: 運営会社の Wikidata ID
    en: Wikidata ID of operating company
  description:
    ja: ブランドからたどった運営会社の Wikidata の項目（QID）。operator_legal_entity_source が brand の行だけに入る
    en: Wikidata item (QID) of the operating company found by following the brand.
      Filled only for rows whose operator_legal_entity_source is brand
- name: alltheplaces_category
  title:
    ja: AllThePlaces の分類
    en: AllThePlaces category
  description:
    ja: 対応の付いた AllThePlaces の店の分類（OpenStreetMap のタグの形。shop=convenience、amenity=pharmacy
      など）。対応の付いていない行は NULL
    en: Category of the matched AllThePlaces shop (in the form of OpenStreetMap tags,
      such as shop=convenience or amenity=pharmacy). NULL for unmatched rows
  dimension: categorical
- name: opening_hours
  title:
    ja: 営業時間
    en: Business hours
  description:
    ja: 対応の付いた AllThePlaces の店の営業時間。各社の公式サイトの店舗検索に載っているものを、OpenStreetMap の opening_hours
      の書き方（Mo-Fr 09:00-21:00; Sa,Su 10:00-20:00 など）のまま入れる。祝日や臨時の休みは入らないことがある。対応の付いていない行と、公式サイトに載っていない店は
      NULL
    en: Opening hours of the matched AllThePlaces shop. Those listed in the store
      search on each company's official site, entered as is in OpenStreetMap opening_hours
      notation (such as Mo-Fr 09:00-21:00; Sa,Su 10:00-20:00). Public holidays and
      temporary closures may not be included. NULL for unmatched rows and shops not
      listed on the official site
  dimension: categorical
- name: list_source
  title:
    ja: 公的な施設一覧の種類
    en: Type in the list of public facilities
  description:
    ja: 公的な施設一覧に載る施設は、名称・住所を採った一覧の種類。care（介護サービス事業所）/ disability（障害福祉サービス等事業所）/ school（学校）/
      medical（医療情報ネット）/ medical_nlftp（国土数値情報の医療機関）/ public_nlftp（国土数値情報の市区町村役場等及び公的集会施設）/
      welfare（国土数値情報の福祉施設）/ childcare（東京都の保育所・児童館・子育て施設）/ public（区市町村の公共施設一覧）/ real_estate（宅地建物取引業者）。一覧に無い店は
      NULL
    en: For facilities in official facility lists, the type of list the name and address
      were taken from. care (long-term care service establishments) / disability (disability
      welfare service establishments, etc.) / school (schools) / medical (Medical
      Information Net) / medical_nlftp (medical institutions in the National Land
      Numerical Information) / public_nlftp (municipal offices, etc. and public meeting
      facilities in the National Land Numerical Information) / welfare (welfare facilities
      in the National Land Numerical Information) / childcare (nursery schools, children's
      centers, and childcare facilities in Tokyo) / public (municipal public facility
      lists) / real_estate (real estate brokers). NULL for stores not in any list
  dimension: categorical
- name: list_code
  title:
    ja: 公的な施設一覧のコード
    en: Code in the list of public facilities
  description:
    ja: list_source の一覧での施設のコード。介護・障害福祉は事業所番号、学校は学校コード、医療情報ネットは ID、区市町村の一覧は施設 ID。コードの無い一覧（国土数値情報の医療機関・公共施設・福祉施設、東京都の社会福祉施設等一覧）は
      NULL
    en: Facility code in the list given by list_source. Establishment number for long-term
      care and disability welfare, school code for schools, ID for the Medical Information
      Net, facility ID for municipal lists. NULL for lists without codes (medical
      institutions, public facilities and welfare facilities of the National Land
      Numerical Information, and the Tokyo list of social welfare facilities, etc.)
- name: duplicate_count
  title:
    ja: まとめた重複の数
    en: Number of merged duplicates
  description:
    ja: この行と同じ店の重複としてまとめ、places.excluded_places に duplicate で残した Overture の行の数
    en: Number of Overture rows merged as duplicates of the same store as this row
      and kept in places.excluded_places as duplicate
- name: match_rule
  title:
    ja: 対応の付け方
    en: Matching method
  description:
    ja: phone（電話番号）/ name（名称）/ romaji（名称のローマ字）。対応の付いていない行は NULL
    en: phone (phone number) / name / romaji (name in romaji). NULL for rows with
      no match
- name: match_distance_m
  title:
    ja: 対応の距離（m）
    en: Correspondence distance (m)
  description:
    ja: 台帳の座標と Overture の位置の距離。台帳に座標の無い店は NULL
    en: Distance between the coordinates in the register and the Overture location.
      NULL for shops without coordinates in the register
- name: industry_detail_code
  title:
    ja: 産業分類（細分類）
    en: Industry classification (detailed class)
  description:
    ja: 日本標準産業分類（平成 25 年改定）の細分類（4 桁）。経済センサス‐活動調査（令和 3 年）と同じ改定で、頭 2 桁は industry_code
      と同じ。頭 3 桁は小分類。台帳・一覧の業種（環境衛生の台帳の種別、医療機関・学校・介護サービス・保育の一覧の種類、「飲食店営業(すし屋)」のような業態）>
      名称とチェーンの名前の規則（「そば」「鮨」「焼鳥」「スターバックス」など）> 公式の店舗一覧（AllThePlaces）の分類 > Overture の分類
      > Foursquare の分類 の順に決める。規則は reference/places/industry_detail_rule.csv にある。決まらなければ
      NULL（屋号だけの飲食店、病院・診療所、障害福祉の事業所、公共施設など）。名称の規則は名称に業態を書いた店にしか当たらず、規則の当たり方は業態で違うので、細分類ごとの件数を比べるときは
      industry_detail_source も見る
    en: 'Japan Standard Industrial Classification (Heisei 25 revision) detailed group
      (4 digits). Same revision as the Reiwa 3 Economic Census for Business Activity;
      the first 2 digits are the same as industry_code. The first 3 digits are the
      minor group. Determined in this order: business type in registers and lists
      (type in environmental health registers, types in lists of medical institutions,
      schools, care services and nursery schools, business formats such as "飲食店営業(すし屋)"
      (restaurant business (sushi shop))) > rules on names and chain names ("そば" (soba),
      "鮨" (sushi), "焼鳥" (yakitori), "スターバックス" (Starbucks), etc.) > classification
      in official store lists (AllThePlaces) > Overture classification > Foursquare
      classification. The rules are in reference/places/industry_detail_rule.csv.
      NULL if not determined (eating places with only a shop name, hospitals and clinics,
      welfare establishments for persons with disabilities, public facilities, etc.).
      Name rules match only shops that state the business format in their name, and
      how often rules match differs by format, so also check industry_detail_source
      when comparing counts by detailed group'
  dimension: categorical
- name: industry_detail_name
  title:
    ja: 産業分類（細分類）の名称
    en: Industry classification (detailed class) name
  description:
    ja: industry_detail_code の日本標準産業分類での名称
    en: Name of industry_detail_code in the Japan Standard Industrial Classification
  dimension: categorical
- name: industry_detail_source
  title:
    ja: 細分類の出典
    en: Source of detailed class
  description:
    ja: registry（台帳・一覧の業種）/ name（名称・Overture の名称・AllThePlaces のブランドに当たった語）/ alltheplaces（公式の店舗一覧の分類）/
      overture（Overture の分類 taxonomy_primary）/ foursquare（Foursquare の分類 fsq_category_labels
      の 1 つ目、reference/places/foursquare_industry_detail.csv で変換）
    en: registry (industry in the register or list) / name (word matched in the name,
      Overture name or AllThePlaces brand) / alltheplaces (category of the official
      store list) / overture (Overture category taxonomy_primary) / foursquare (first
      of the Foursquare category fsq_category_labels, converted with reference/places/foursquare_industry_detail.csv)
  dimension: categorical
- name: registry_unlisted
  title:
    ja: 台帳にない飲食店
    en: Restaurants not in the register
  description:
    ja: 店の区市町村の食品の営業許可台帳を読んでいて（city_registry_kinds に food を含む）、この店が地図データだけに載る飲食店（publish_basis
      が map_data、industry_code が 76 か 77）のとき true。それ以外は false。台帳が古い区市町村では、台帳の後に開いた店も
      true になる（台帳の時点は city_food_registry_as_of_date）
    en: true when the ward or municipality's food business permit ledger for the shop
      has been read (city_registry_kinds includes food) and the shop is a food establishment
      listed only in map data (publish_basis is map_data and industry_code is 76 or
      77). Otherwise false. Where the register is old, shops opened after it are also
      true (see city_food_registry_as_of_date)
  dimension: categorical
- name: operating_probability
  title:
    ja: 営業している見込み
    en: Probability of operating
  description:
    ja: 飲食店（industry_code が 76 か 77）が今も営業している見込み（0〜1）。店の数を数えるときは、この列ではなく count_weight
      を合計する。やめた店は届け出ずに台帳に残ることがあるが 1 店ずつは見分けられないので、根拠の種類ごとの割合で表す。台帳の店は許可からの年数が経つほど小さく（6
      年で 0.61）、公式の店舗一覧か公的な施設一覧に載る店は 1、閉店は 0。地図データだけの店は、地図の飲食店の 0.49 が営業しているとみて、その区市町村で台帳と対応した分を除いた残りを等しく割り当てる（台帳がほとんどの店を載せる区市町村では
      0、台帳の無い区市町村では最大 0.49）。飲食店でない店は NULL。個々の店が営業しているかどうかの判定には使えない
    en: Probability (0 to 1) that a restaurant (industry_code 76 or 77) is still operating.
      To count restaurants, sum count_weight, not this column. Closed restaurants
      can stay in registers without notice and cannot be identified one by one, so
      the value is a rate for each type of evidence. For restaurants in a register
      it falls with the years since the permit (0.61 at 6 years); it is 1 for those
      in an official store list or a public facility list, and 0 for closed ones.
      For restaurants only in map data, 0.49 of the restaurants on the map are taken
      to be operating, and the part of that share not already matched to a register
      in the municipality is spread evenly over them (0 where the register lists most
      restaurants, up to 0.49 where there is no register). NULL for places that are
      not restaurants. It does not tell whether a particular restaurant is operating
- name: count_weight
  title:
    ja: 数えるときの重み
    en: Count weight
  description:
    ja: 店の数を数えるときに、行数の代わりに合計する値（0〜1）。閉店は 0、飲食店でない店と、公式の店舗一覧か公的な施設一覧に載る店は 1、台帳の飲食店は
      operating_probability と同じ値。地図データだけの飲食店は、その区市町村の台帳に載っていない店を、地図にも無い店を含めて表す。台帳がほとんどの店を載せる県では、台帳の飲食店が地図の飲食店
      1 件あたり 0.93 件あるので、台帳の無い区市町村では 0.93、台帳が一部の店を載せる区市町村ではその分だけ小さく、ほとんどの店を載せる区市町村では
      0。registry_unlisted が true の店も、除かずに合計する。個々の店が営業しているかどうかの判定には使えない
    en: Value (0 to 1) to sum instead of counting rows when counting stores. It is
      0 for closed ones, 1 for places that are not restaurants and for those in an
      official store list or a public facility list, and the same as operating_probability
      for restaurants in a register. A restaurant only in map data stands for the
      restaurants missing from the municipality's register, including ones missing
      from the map. In prefectures whose registers list most restaurants there are
      0.93 registered restaurants per restaurant on the map, so the value is 0.93
      where there is no register, smaller where the register lists some restaurants,
      and 0 where it lists most of them. Include rows where registry_unlisted is true
      in the sum. It does not tell whether a particular restaurant is operating
- name: existence_source_count
  title:
    ja: 実在の出典の数
    en: Number of sources of existence
  description:
    ja: existence_sources の数（0〜4）。出典が多いほど、別々の情報源がこの店を載せている。今も営業していることの保証ではない
    en: Number of existence_sources (0-4). The more sources, the more independent
      information sources list this store. It does not guarantee that the store is
      still open
- name: existence_sources
  title:
    ja: 実在の出典
    en: Source of existence
  description:
    ja: この店を載せている独立した情報源の一覧。registry（台帳か公的な施設一覧）/ official_store_list（AllThePlaces
      の公式の店舗）/ overture（Overture Maps。Overture が Foursquare から取り込んだ行と、official_store_list
      に数えた店で AllThePlaces から取り込んだ行は数えない）/ foursquare（Foursquare OS Places で閉店になっていない行）
    en: List of independent information sources that list this store. registry (ledger
      or public facility list) / official_store_list (official stores from AllThePlaces)
      / overture (Overture Maps. Rows that Overture imported from Foursquare, and
      rows imported from AllThePlaces for stores counted in official_store_list, are
      not counted) / foursquare (rows in Foursquare OS Places not marked closed)
- name: foursquare_place_id
  title:
    ja: Foursquare の ID
    en: Foursquare ID
  description:
    ja: 同じ店とみなした Foursquare OS Places の行（foursquare.places.place の fsq_place_id）。電話番号が同じで
      500m 以内か、名称が同じで 100m 以内の行。複数あれば閉店でない行、確認した日の新しい行の順に採る
    en: Foursquare OS Places row regarded as the same shop (fsq_place_id of foursquare.places.place).
      A row with the same phone number within 500m, or the same name within 100m.
      If there are several, taken in order of rows not closed, then rows with the
      newest verification date
- name: foursquare_match_rule
  title:
    ja: Foursquare との対応の付け方
    en: How the match with Foursquare was made
  description:
    ja: phone（電話番号）/ name（名称と位置）
    en: phone (phone number) / name (name and location)
- name: foursquare_refreshed_date
  title:
    ja: Foursquare が確認した日
    en: Date confirmed by Foursquare
  description:
    ja: Foursquare がこの場所の情報を最後に確認した日（date_refreshed）
    en: Date Foursquare last checked the information of this place (date_refreshed)
- name: foursquare_closed_date
  title:
    ja: Foursquare の閉店日
    en: Foursquare closure date
  description:
    ja: Foursquare が閉店・廃止と判定した日（date_closed）。営業中なら NULL
    en: Date Foursquare judged it closed or discontinued (date_closed). NULL if operating
- name: foursquare_flags
  title:
    ja: Foursquare の未確認の報告
    en: Unverified Foursquare report
  description:
    ja: Foursquare の利用者の報告で付き、配布元がまだ裏付けていない印（closed・doesnt_exist など）。「, 」区切り
    en: Flag added from reports by Foursquare users that the distributor has not yet
      verified (closed, doesnt_exist, etc.). Separated by ', '
- name: wikidata_id
  title:
    ja: Wikidata の QID
    en: Wikidata QID
  description:
    ja: 名前が同じで 300m 以内の Wikidata の項目（Q で始まる ID）。queria/wikidata の wikidata.items.items
      の id と結合できる。対応の無い行は NULL
    en: Wikidata item (ID starting with Q) with the same name within 300m. Joins to
      id of wikidata.items.items in queria/wikidata. NULL for rows with no match
- name: first_listed_date
  title:
    ja: 初めて載った日（出典）
    en: Date first listed (source)
  description:
    ja: 同じ店とみなした Foursquare・Overture・AllThePlaces の行のうち、いちばん早く載った日。遅くともこの日には店があったことを表す（開業日の上限の目安）。Foursquare
      は登録日（date_created）、Overture は GERS の台帳で初めて現れたリリース（2025-06-25 はその日かそれより前）、AllThePlaces
      は同じ施設（ID が変わったものを含む）が履歴で初めて現れた実行。どれとも対応が無い店は NULL
    en: The earliest listing date among the Foursquare, Overture, and AllThePlaces
      rows regarded as the same shop. Indicates that the shop existed by this date
      at the latest (a guide to the upper bound of the opening date). For Foursquare,
      the registration date (date_created); for Overture, the release in which it
      first appears in the GERS registry (2025-06-25 means that date or earlier);
      for AllThePlaces, the run in which the same facility (including ones whose ID
      changed) first appears in the history. NULL for shops with no match in any of
      them
- name: first_listed_source
  title:
    ja: 初めて載った日の出典
    en: Source of the first listing date
  description:
    ja: first_listed_date を採った出典。foursquare・overture・alltheplaces のどれか
    en: Source from which first_listed_date was taken. One of foursquare, overture,
      alltheplaces
- name: first_seen_at
  title:
    ja: 初めて載った時刻
    en: Time first listed
  description:
    ja: この店を初めて載せたビルドの時刻（places.place_history の valid_from の最小）。店の開業の日ではない。2026-12-02
      より前から載っていた店も 2026-12-02 以降の値になる
    en: Time of the build that first listed this store (minimum of valid_from in places.place_history).
      Not the date the store opened. Stores listed since before 2026-12-02 also have
      values on or after 2026-12-02
- name: geometry
  title:
    ja: ジオメトリ
    en: Geometry
  description:
    ja: latitude / longitude の POINT
    en: POINT of latitude / longitude
---
# 店・施設

1 行が 1 店・施設です。台帳・公的な一覧・公式の店舗一覧・地図データ（Overture Maps）のどれかに載っている店・施設を収録します。

- 今も営業していることは保証しません。どの行も出典の時点の情報で、実際の営業の状況と合わないことがあります
- 根拠の種類（`publish_basis`・`evidence`）と古さ（`permit_age_years`）で絞れます。地図データだけが根拠の行（`publish_basis` が `map_data`）は、台帳や一覧で営業を確認しておらず、ほかの行より閉店した店が混じりやすくなります
- 飲食店の数は、行数ではなく `count_weight` の合計で数えてください。行数には、届け出ずにやめた店が入り、台帳の無い地域では地図に無い店が抜けます
- 誤りは queria.io のこのデータセットのページから通報できます

根拠（`publish_basis`）は、次のいずれかです。

- 保健所の台帳: 食品の営業許可・届出と、多摩・島しょの理容所・美容所・クリーニング所・旅館
- 公的な施設一覧: 介護サービス事業所・医療機関と薬局・学校・認可保育所・児童館・区市町村の子育て施設と公共施設
- AllThePlaces（各社の公式サイトの店舗検索）
- 地図データ（Overture Maps）

台帳と一覧を軸に Overture Maps の施設と突き合わせ、状態（`status`）を付けています。

- `confirmed`: 台帳・一覧にあり、Overture と対応が付いた店。台帳の一覧が作られた後に許可の期限が来た店も、閉店の手がかりが無ければここに入ります（`permit_expire_date` が過去の日付になります）
- `registry_only`: 台帳・一覧にあり、Overture に無い店
- `closed`: 一覧の時点で期限が切れていた許可か、廃業の届出のある許可にだけ対応が付いた Overture の行と、期限が切れていて閉店の手がかりがある Overture の行
- `official_store`: 台帳・一覧に無く AllThePlaces の店と対応の付いた Overture の行と、Overture の行とも台帳・一覧の店とも対応の付かない AllThePlaces の店（位置・名称・分類は AllThePlaces の値）
- `map_only`: 台帳・一覧・AllThePlaces のどれにも無い Overture の行。店でないもの・閉店の手がかりがあるもの・重複は `places.excluded_places` に除きます

`is_open` は、出典の時点で営業しているとみなせる `confirmed`・`registry_only`・`official_store` で true です。`map_only` は NULL です。

範囲は全国の区市町村です。

- 店の台帳を読んだ区市町村は、`city_registry_kinds` が NULL でない行で判定できます。食品の台帳がいつの時点の一覧かは `city_food_registry_as_of_date` にあります
- 東京都は、23 区のうち中央区・港区・新宿区・台東区・江東区・品川区・世田谷区・渋谷区と、八王子市・町田市を除く多摩・島しょです
- ほかの道府県は、区市町村か都道府県が食品の営業許可台帳を公開しているところです（沖縄・鹿児島・熊本・岐阜・福島・三重などはほぼ全域、大阪府は大阪市・堺市・東大阪市・豊中市など）
- 台帳の無い区市町村の飲食店などは、公式の店舗一覧と地図データだけで収録しています
