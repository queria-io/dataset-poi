---
$schema: https://queria.io/schemas/table/v1.json
table: places.place
title: 店・施設
description: 1 行が 1 店。台帳・公的な一覧・公式の店舗一覧・地図データ（Overture Maps）のどれかに載っている店・施設を載せる。今も営業していることは保証しない。どの行も出典の時点の情報で、実際の営業の状況と合わないことがある。根拠の種類（publish_basis・evidence）と古さ（permit_age_years）で絞れる。地図データだけが根拠の行（publish_basis が map_data）は台帳や一覧で営業を確かめておらず、ほかの行より閉店した店が混じりやすい。誤りは queria.io のこのデータセットのページから通報できる。根拠（publish_basis）は、保健所の台帳（食品の営業許可・届出と、多摩・島しょの理容所・美容所・クリーニング所・旅館）、公的な施設一覧（介護サービス事業所・医療機関と薬局・学校・認可保育所・児童館・区市町村の子育て施設と公共施設）、AllThePlaces（各社の公式サイトの店舗検索）、地図データ（Overture Maps）のどれか。台帳と一覧を芯にして Overture Maps の施設と突き合わせ、状態（status）を付けた。confirmed は台帳・一覧にあり Overture と対応が付いた店、registry_only は台帳・一覧にあり Overture に無い店、closed は期限切れの許可にだけ対応が付いた Overture の行、official_store は台帳・一覧に無く AllThePlaces の店と対応の付いた Overture の行と、Overture の行とも台帳・一覧の店とも対応の付かない AllThePlaces の店（位置・名称・分類は AllThePlaces）、map_only は台帳・一覧・AllThePlaces のどれにも無い Overture の行（店でないもの・閉店の手がかりがあるもの・重複は places.place_excluded に除く）。is_open は、出典の時点で営業しているとみなせる confirmed・registry_only・official_store で真になる。map_only は NULL。範囲は全国の区市町村。店の台帳を読んだ区市町村は city_registry_kinds が NULL でないもので、東京都は 23 区のうち中央区・港区・新宿区・台東区・江東区・品川区・世田谷区・渋谷区と、八王子市・町田市を除く多摩・島しょ。ほかの道府県は、区市町村か都道府県が食品の営業許可台帳を公開しているところ（沖縄・鹿児島・熊本・岐阜・福島・三重などはほぼ全域、大阪府は大阪市・堺市・東大阪市・豊中市など）。台帳の無い区市町村の飲食店などは、公式の店舗一覧と地図データだけで載せている。渋谷区の台帳は業種が空なので、飲食店営業以外の食品の許可（菓子製造業など）も入る。
keywords:
  - POI
  - 店舗
  - 飲食店
  - 営業許可
  - 名寄せ
fields:
  - name: poi_id
    title: ID
    description: この表の中で一意の ID。台帳・一覧の店は名称と住所から、official_store・map_only の行は Overture の ID（Overture の行の無い official_store は AllThePlaces の ID）から作る
  - name: status
    title: 状態
    description: confirmed / registry_only / closed / official_store / map_only
  - name: evidence
    title: 根拠
    description: この行が台帳・一覧・公式の店舗に載っているという根拠の種類の一覧。営業中であることの保証ではない。closed の行は、期限切れの許可という台帳の根拠を持つ。registry（食品・環境衛生の台帳）/ public_facility_list（公的な施設一覧）/ official_store_list（AllThePlaces の公式の店舗）/ map_data（台帳・一覧・AllThePlaces に無い Overture の行）。利用者の報告を確かめたもの（user_report_verified）を足す予定
  - name: publish_basis
    title: 載せた根拠
    description: evidence の先頭。registry > public_facility_list > official_store_list > map_data の順
  - name: registry_replaced
    title: 同じ区画が別の店に替わった
    description: 同じ区画（建物名と号室か階まで同じ住所）に、この店の最新の許可日より後に別の店の新規の許可・届出が出た。閉店した見込みが高いので台帳を根拠に数えず、ほかの根拠が無ければ places.place_unverified に入る。この表では、公的な一覧か AllThePlaces の根拠がある行だけが真になる
  - name: registry_replaced_on
    title: 別の店の許可日
    description: registry_replaced の別の店の最初の許可日
  - name: permit_age_years
    title: 許可からの年数
    description: 台帳の最新の許可日・確認日から今日までの年数。都の食品の台帳の「更新」の行は当初の許可日で、環境衛生の台帳は開設のときの確認日なので、長く続く店ほど大きい。公開から外す理由には使わない
  - name: is_open
    title: 営業中とみなすか
    description: status が confirmed・registry_only・official_store なら真、closed なら偽、map_only は NULL。出典の時点の状態で、今の営業を保証しない
  - name: city_code
    title: 市区町村コード
    description: 5 桁（検査数字なし）。台帳・一覧の店はその所在地の、official_store・map_only の行は Overture か AllThePlaces の位置の市区町村
    semantic: {role: entity, name: city}
  - name: local_government_code
    title: 全国地方公共団体コード
    description: 6 桁（検査数字つき）。city_code に検査数字を付けたもの
    semantic: {role: entity, name: city}
  - name: city_registry_kinds
    title: 区市町村の台帳
    description: この行の区市町村を管轄する保健所の台帳として突き合わせに使った種類（food は食品の営業許可・届出、sanitation は理容所・美容所・クリーニング所・旅館）。NULL の区市町村は台帳が無く、飲食店などは公式の店舗一覧（AllThePlaces）と地図データ（Overture Maps）だけで載せている。都道府県の台帳は、保健所設置市・特別区（独自の保健所を持つ市と東京 23 区）には数えない。台帳で営業を確認した店に絞るときは、この列が NULL でない区市町村を使う
  - name: name
    title: 名称
    description: 台帳・一覧の名称。台帳・一覧に無い行で公式の店舗一覧（AllThePlaces）と対応したものは、一覧のブランドと支店名。それ以外は Overture の名称（日本語があればそれ）
  - name: name_romaji
    title: 名称（ローマ字）
    description: 名称から法人格・記号・空白と語尾の駅名を外し、ヘボン式のローマ字にしたもの。長音の書き分けを潰してあるので、表示ではなく検索に使う
  - name: address
    title: 住所
    description: 台帳の所在地。台帳に無い行は Overture の住所
  - name: building
    title: 建物名
    description: 環境衛生の台帳の建物名。ほかの台帳と Overture の行は NULL
  - name: latitude
    title: 緯度
  - name: longitude
    title: 経度
  - name: location_source
    title: 位置の出典
    description: overture（Overture の位置）/ registry（台帳の座標）/ alltheplaces（公式の店舗一覧の位置）。Overture > 台帳 > 公式の店舗一覧 の順に採る
  - name: phone
    title: 電話番号
    description: 台帳の電話番号。台帳に無ければ Overture の 1 件目
  - name: websites
    title: Web サイト
    description: Overture の Web サイト。複数ある場合は半角スペース区切り
  - name: basic_category
    title: Overture の基本カテゴリ
  - name: industry_code
    title: 産業分類（中分類）
    description: 日本標準産業分類の中分類（2 桁）。台帳・一覧の店は業種から決めたもの（旅館 75、理容所・美容所・クリーニング所 78、学校・幼稚園 81、病院・診療所・歯科診療所・助産所 83、介護サービス事業所・保育所・児童館 85、薬局 60、飲食店営業 76、弁当屋・仕出し屋 77、コンビニ・スーパー・そうざい店・食料品の販売業・菓子製造業 58）。台帳・一覧から決まらなければ Overture の分類から当てたもの（overture_industry_code）。台帳の無い店と、台帳の業種が業態を表さない店（一般飲食店・細分の無い飲食店営業・業種の空の台帳）は、AI が付けたもの（industry_code_source が ai）。決まらなければ NULL
  - name: industry_code_source
    title: 産業分類の出典
    description: registry（台帳・一覧の業種）/ overture（Overture の分類）/ rule（non_restaurant_kind の規則で決めた）/ ai（AI が店名・Overture の名称と分類・台帳の業種・Web サイトの URL から付けた。industry_code・category_group・food_kind に誤りを含む）/ alltheplaces（公式の店舗一覧の分類から当てた）
  - name: non_restaurant_kind
    title: 飲食店でない飲食店営業
    description: 飲食店営業の許可を持つが、客が食事に来る店ではないもの。karaoke（カラオケ。産業分類を 80 娯楽業にする）/ facility_canteen（作業所・大学・事業所・病院などの施設の中の食堂。産業分類を NULL、分類を「その他」にする）
  - name: category_group
    title: 分類
    description: 地図で絞り込むための分類。飲食 / 食料品小売 / その他小売 / 理美容 / クリーニング / 自動車 / 宿泊 / 医療 / 介護福祉 / 教育 / 娯楽 / 金融 / 生活サービス / 公共 / その他。industry_code から決め、78 は台帳の業種か Overture の分類でクリーニングと理美容に、59・60 の自動車の販売とガソリンスタンドと 89 を自動車に、85 の保育所・児童館・子育て施設を教育に、医療情報ネットの薬局（60）を医療に分ける。区市町村の公共施設一覧の施設は公共。industry_code_source が ai の行は AI が付けた分類。それ以外で industry_code が NULL の行は NULL
  - name: food_kind
    title: 飲食の細分類
    description: category_group が飲食の店の業態。AI が付けたもので、誤りを含む。台帳の業種で分類を決めた行にも付く。カフェ・喫茶 / ラーメン / そば・うどん / 寿司 / 和食 / 焼肉 / 焼き鳥・串 / 居酒屋 / バー・スナック / 中華 / 洋食 / イタリアン / フレンチ / エスニック / ファストフード / ファミレス / 定食・食堂 / カレー / 弁当・惣菜 / パン・スイーツ / その他。AI の判定の無い行は NULL
  - name: overture_industry_code
    title: Overture の産業分類（中分類）
    description: Overture の分類から当てた日本標準産業分類の中分類（2 桁）。overturemaps.places.category による
  - name: registry_kinds
    title: 台帳の種類
    description: food（食品の営業許可・届出）/ sanitation（環境衛生の台帳）/ facility_list（公的な施設一覧）。複数にある店は「, 」区切り
  - name: permit_application_types
    title: 許可の申請の種類
    description: 都の食品の台帳の「新規」「更新」。複数あるときは「 / 」区切り。届出と、申請の種類の無い台帳は NULL
  - name: opened_on
    title: 開業日
    description: 店を今の営業者が開けた日とみなせる日。都の食品の台帳の新規の許可日（営業者が替わったときも新規の許可になる）と、環境衛生の台帳の確認・許可日のうち一番古いもの。2021-06-01 以降の新規の許可日は、法改正のあとの許可の取り直しと区別できないので使わない。更新の許可を持つ店は新規の許可日が台帳に残っていないので NULL。23 区の食品の台帳は申請の種類が無いので NULL
  - name: opened_on_basis
    title: 開業日の根拠
    description: food_permit_new（都の食品の台帳の新規の許可日）/ sanitation_permit（環境衛生の台帳の確認日・許可日）
  - name: business_types
    title: 許可の業種
    description: 台帳の業種。1 店が複数の許可を持つときは「 / 」区切り
  - name: permit_count
    title: 許可の数
    description: この店にまとめた台帳の許可の数
  - name: permit_date_latest
    title: 最新の許可日
    description: 許可日（届出は届出日）のうち最も新しいもの。台帳に許可日の無い区市町村は NULL
  - name: permit_expire_date
    title: 有効期限
    description: 許可の有効期限のうち最も遅いもの。台帳に有効期限の無い区市町村（世田谷区・品川区・多摩・島しょ）は NULL
  - name: registry_sources
    title: 台帳の出典
    description: 台帳の取得元。複数あるときは「 / 」区切り
  - name: registry_license_ids
    title: 台帳のライセンス
  - name: overture_id
    title: Overture の GERS ID
    description: 対応の付いた Overture の行の ID（overturemaps.places.place の id）。この表の中で一意
  - name: overture_name
    title: Overture の名称
  - name: overture_confidence
    title: Overture の確からしさ
    description: その施設が実在する確からしさを Overture が 0〜1 で推定した値
  - name: overture_operating_status
    title: Overture の営業状態
    description: open / permanently_closed / temporarily_closed。ほとんどの行で NULL
  - name: overture_source_licenses
    title: Overture のライセンス
    description: Overture の行に適用されるライセンス。「, 」区切り。Apache-2.0 を含む行は Foursquare 由来で、データセットの説明にある NOTICE が適用される
  - name: overture_release
    title: Overture のリリース
  - name: overture_last_seen_release
    title: Overture で最後に見えたリリース
    description: 対応する Overture の点があれば最新のリリース。点が無く、同じ店に見える点が前のリリースにあって最新で消えていれば、その点が最後に見えたリリース。Overture は配布元に直近 2 か月ほどのリリースしか残さないので、遡れるのはそこまで
  - name: website_status
    title: Web サイトの状態
    description: Overture の Web サイトを確かめた結果。ok（開く）/ domain_changed（別のドメインに飛ばされる）/ not_found（404・410 か、ドメインが引けない）/ error（タイムアウト・5xx・403 など、決められない）。口コミ・予約・SNS など載せ先のページだけの行と、確かめていない行は NULL。確かめるのは confirmed の行と、scripts/check_websites.py に --cities で渡した区市町村の、台帳・一覧と対応の付かない Overture の行
  - name: website_checked_at
    title: Web サイトを確かめた日時
  - name: website_final_url
    title: Web サイトのリダイレクト先
  - name: closure_signal
    title: 閉店の手がかり
    description: 立った手がかりを「, 」区切りで持つ。overture_dropped（同じ店に見える Overture の点が最新のリリースから消えた）/ website_not_found（Web サイトが 404・410 か、ドメインが引けない）/ registry_dropped（前のビルドで対応していた台帳の店が、今の台帳に無いか有効でなくなった）。手がかりが立っても status は変えない。domain_changed はブランドやドメインの移行でも立つので手がかりにしない
  - name: alltheplaces_id
    title: AllThePlaces の ID
    description: Overture の行と同じ店とみなした AllThePlaces の店（alltheplaces.places.place の place_id）。各社の公式サイトの店舗検索に載っている店
  - name: alltheplaces_brand
    title: AllThePlaces のブランド
  - name: duplicate_count
    title: まとめた重複の数
    description: この行と同じ店の重複としてまとめ、places.place_excluded に duplicate で残した Overture の行の数
  - name: match_rule
    title: 対応の付け方
    description: phone（電話番号）/ name（名称）/ romaji（名称のローマ字）/ ai（places.match_candidate の組を AI が同じ店と判定した）。対応の付いていない行は NULL
  - name: match_distance_m
    title: 対応の距離（m）
    description: 台帳の座標と Overture の位置の距離。台帳に座標の無い店は NULL
  - name: geometry
    title: ジオメトリ
    description: latitude / longitude の POINT
themes: [commerce_services]
---
