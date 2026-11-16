---
$schema: https://queria.io/schemas/table/v1.json
table: places.place_excluded
title: 店として載せなかった施設
description: 1 行が Overture Maps の行 1 つか、公的な施設一覧の施設 1 つ。places.place と同じ区市町村の、台帳と公的な施設一覧のどれとも対応の付かない Overture の行のうち除外の理由のあるものと、店舗データの範囲の外の一覧の施設（exclude_reason）。unattended は人のいない設備（ATM・駐車場・証明写真機など）、not_store は駅・バス停・駅の事務室と空港やロビーのラウンジ・待合所、defunct_brand はブランドが無くなった店（サンクス・サークルK・am/pm・ココストア）、no_industry は分類から産業分類の中分類が決まらない行（川・橋などの地物を含む）、out_of_city は住所の区市町村と位置の区市町村が食い違う行、duplicate は別の行と同じ店の重複（まとめ先は duplicate_of）、low_confidence は Overture のデータセットが確からしさが低いとした行、closed_signal は Overture が閉店としているか、Web サイトのドメインが引けないかトップページが 404・410 の行、out_of_scope は区市町村の公共施設一覧に載る土地（用地・市有地など）・公園・緑地・広場・駐車場・倉庫など店舗データの範囲の外の施設、not_public は一般の客が入れない会社の中の売店・食堂の台帳の店（どちらも Overture の列は NULL）。
keywords:
  - POI
  - 名寄せ
fields:
  - name: poi_id
    title: ID
    description: Overture の ID（out_of_scope・not_public は台帳・一覧の名称と住所）から作った ID。places.place の poi_id と重ならない
  - name: registry_sources
    title: 一覧の出典
    description: out_of_scope・not_public の行の台帳・一覧の出典。ほかの行は NULL
  - name: exclude_reason
    title: 載せなかった理由
    description: unattended（人のいない設備・証明写真機）/ no_industry / out_of_city / duplicate / low_confidence / closed_signal / not_store（駅・バス停・空港やロビーのラウンジ）/ defunct_brand（ブランドが無くなった店）/ out_of_scope / not_public（一般の客が入れない会社の中の売店・食堂）
  - name: duplicate_of
    title: まとめ先
    description: exclude_reason が duplicate の行の、まとめ先の poi_id。まとめ先は places.place・公開していない行・この表の行（Overture のデータセットが重複とした元の行が、確からしさが低いなどで除外されたとき）のどれか。元の行が範囲の外の区市町村にあるときは NULL
  - name: duplicate_rule
    title: まとめ方
    description: registry（台帳・一覧の店と同じ店とみなせる）/ alltheplaces（AllThePlaces の同じ店）/ phone（電話番号が同じで名称が同じ店のものとみなせ 200m 以内）/ name（正規化した名称が同じで 100m 以内）。Overture のデータセットが重複とした行は NULL
  - name: duplicate_distance_m
    title: まとめ先との距離（m）
  - name: city_code
    title: 市区町村コード
    description: 5 桁（検査数字なし）。Overture の位置の市区町村
    semantic: {role: entity, name: city}
  - name: local_government_code
    title: 全国地方公共団体コード
    semantic: {role: entity, name: city}
  - name: address_city_code
    title: 住所の市区町村コード
    description: Overture の住所（無ければ address_locality）の頭の区市町村名から読んだコード。読めなければ NULL
  - name: name
    title: 名称
  - name: address
    title: 住所
  - name: latitude
    title: 緯度
  - name: longitude
    title: 経度
  - name: phone
    title: 電話番号
  - name: websites
    title: Web サイト
  - name: basic_category
    title: Overture の基本カテゴリ
  - name: industry_code
    title: 産業分類（中分類）
  - name: category_group
    title: 分類
  - name: overture_id
    title: Overture の GERS ID
  - name: overture_exclude_reason
    title: Overture のデータセットの除外の理由
    description: overturemaps.places.place の exclude_reason（low_confidence / duplicate）
  - name: overture_confidence
    title: Overture の確からしさ
  - name: overture_operating_status
    title: Overture の営業状態
  - name: overture_source_licenses
    title: Overture のライセンス
  - name: overture_release
    title: Overture のリリース
  - name: website_status
    title: Web サイトの状態
  - name: alltheplaces_id
    title: AllThePlaces の ID
  - name: geometry
    title: ジオメトリ
published: false
themes: [commerce_services]
---
