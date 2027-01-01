---
$schema: https://fdl.queria.io/schemas/table/v1.json
table: places.excluded_places
title:
  ja: 店として載せなかった施設
  en: Facilities not included as shops
description:
  ja: '1 行が Overture Maps の行 1 つか、公的な施設一覧の施設 1 つです。`places.places` に載せなかった行を、除外の理由（`exclude_reason`）とともに収録します。


    - `places.places` と同じ区市町村の、台帳と公的な施設一覧のどれとも対応の付かない Overture の行のうち、除外の理由のあるもの

    - 店舗データの範囲の外の一覧の施設

    - `out_of_scope` と `not_public` の行は、Overture の列が NULL です


    除外の理由（`exclude_reason`）の一覧は、このテーブルのガイドにあります。'
  en: 'Each row is one Overture Maps row or one facility from a public facility list.
    The table has the rows that were not put in `places.places`, with the reason for
    exclusion (`exclude_reason`).


    - Overture rows in the same municipalities as `places.places` that are matched
    with neither a registry nor a public facility list and that have a reason for
    exclusion

    - Facilities in lists that are outside the scope of the shop data

    - For rows of `out_of_scope` and `not_public`, the Overture columns are NULL


    The list of exclusion reasons (`exclude_reason`) is in the guide for this table.'
topics:
- POI
- 名寄せ
columns:
- name: poi_id
  title: ID
  description:
    ja: Overture の ID（out_of_scope・not_public は台帳・一覧の名称と住所）から作った ID。places.places
      の poi_id と重ならない
    en: ID made from the Overture ID (for out_of_scope and not_public, the name and
      address in the register or list). Does not overlap with poi_id of places.places
- name: registry_sources
  title:
    ja: 一覧の出典
    en: Source of the list
  description:
    ja: out_of_scope・not_public の行の台帳・一覧の出典。ほかの行は NULL
    en: Source register or list for rows with out_of_scope or not_public. NULL for
      other rows
- name: exclude_reason
  title:
    ja: 載せなかった理由
    en: Reason for exclusion
  description:
    ja: unattended（人のいない設備・証明写真機）/ no_industry / out_of_city / duplicate / low_confidence
      / closed_signal / not_store（駅・バス停・空港やロビーのラウンジ）/ defunct_brand（ブランドが無くなった店）/
      not_in_official_list（全店の一覧があるチェーンの、一覧に無い店）/ out_of_scope / not_public（一般の客が入れない会社の中の売店・食堂）
    en: unattended (unmanned equipment, photo booths) / no_industry / out_of_city
      / duplicate / low_confidence / closed_signal / not_store (stations, bus stops,
      airport or lobby lounges) / defunct_brand (stores of brands that no longer exist)
      / not_in_official_list (stores not on the list, for chains that have a list
      of all stores) / out_of_scope / not_public (shops and cafeterias inside companies
      that general customers cannot enter)
- name: duplicate_of
  title:
    ja: まとめ先
    en: Merge target
  description:
    ja: exclude_reason が duplicate の行の、まとめ先の poi_id。まとめ先は places.places・公開していない行・この表の行（Overture
      のデータセットが重複とした元の行が、確からしさが低いなどで除外されたとき）のどれか。元の行が範囲の外の区市町村にあるときは NULL
    en: For rows whose exclude_reason is duplicate, the poi_id they were merged into.
      The target is one of places.places, an unpublished row, or a row of this table
      (when the original row that the Overture dataset marked as duplicated was excluded,
      for example for low confidence). NULL when the original row is in a municipality
      outside the coverage
- name: duplicate_rule
  title:
    ja: まとめ方
    en: Merge method
  description:
    ja: registry（台帳・一覧の店と同じ店とみなせる）/ alltheplaces（AllThePlaces の同じ店）/ brand_alias（チェーンを略称の名前で載せた点を、300m
      以内のそのチェーンの一覧の店にまとめた）/ phone（電話番号が同じで名称が同じ店のものとみなせ 200m 以内）/ name（正規化した名称が同じで
      100m 以内）。Overture のデータセットが重複とした行は NULL
    en: registry (can be regarded as the same store as one in a register or list)
      / alltheplaces (same store in AllThePlaces) / brand_alias (a point listing a
      chain under an abbreviated name was merged into a store in that chain's list
      within 300m) / phone (same phone number, names can be regarded as the same store,
      within 200m) / name (same normalized name, within 100m). NULL for rows that
      the Overture dataset marked as duplicates
- name: duplicate_distance_m
  title:
    ja: まとめ先との距離（m）
    en: Distance to the merge target (m)
- name: city_code
  title:
    ja: 市区町村コード
    en: Municipality code
  description:
    ja: 5 桁（検査数字なし）。Overture の位置の市区町村
    en: 5 digits (without check digit). Municipality of the Overture position
  entity: jp.city
- name: local_government_code
  title:
    ja: 全国地方公共団体コード
    en: Local government code
  entity: jp.city
- name: address_city_code
  title:
    ja: 住所の市区町村コード
    en: Municipality code of address
  description:
    ja: Overture の住所（無ければ address_locality）の頭の区市町村名から読んだコード。読めなければ NULL
    en: Code read from the municipality name at the start of the Overture address
      (address_locality if absent). NULL if it cannot be read
- name: name
  title:
    ja: 名称
    en: Name
- name: full_address
  title:
    ja: 住所
    en: Address
- name: latitude
  title:
    ja: 緯度
    en: Latitude
- name: longitude
  title:
    ja: 経度
    en: Longitude
- name: phone
  title:
    ja: 電話番号
    en: Phone number
- name: websites
  title:
    ja: Web サイト
    en: Website
- name: basic_category
  title:
    ja: Overture の基本カテゴリ
    en: Overture basic category
- name: industry_code
  title:
    ja: 産業分類（中分類）
    en: Industry classification (major group)
- name: category_group
  title:
    ja: 分類
    en: Classification
- name: overture_id
  title:
    ja: Overture の GERS ID
    en: Overture GERS ID
- name: overture_exclude_reason
  title:
    ja: Overture のデータセットの除外の理由
    en: Reason for exclusion of Overture dataset
  description:
    ja: overturemaps.places.place の exclude_reason（low_confidence / duplicate）
    en: exclude_reason of overturemaps.places.place (low_confidence / duplicate)
- name: overture_confidence
  title:
    ja: Overture の確からしさ
    en: Overture confidence
- name: overture_operating_status
  title:
    ja: Overture の営業状態
    en: Overture operating status
- name: overture_source_licenses
  title:
    ja: Overture のライセンス
    en: Overture license
- name: overture_release
  title:
    ja: Overture のリリース
    en: Overture release
- name: website_status
  title:
    ja: Web サイトの状態
    en: Website status
- name: alltheplaces_id
  title:
    ja: AllThePlaces の ID
    en: AllThePlaces ID
- name: geometry
  title:
    ja: ジオメトリ
    en: Geometry
hidden: true
---
# 店として載せなかった施設

1 行が Overture Maps の行 1 つか、公的な施設一覧の施設 1 つです。`places.places` に載せなかった行を、除外の理由（`exclude_reason`）とともに収録します。対象は次の 2 種類です。

- `places.places` と同じ区市町村の、台帳と公的な施設一覧のどれとも対応の付かない Overture の行のうち、除外の理由のあるもの
- 店舗データの範囲の外の一覧の施設

除外の理由は次のとおりです。

- `unattended`: 人のいない設備（ATM・駐車場・証明写真機など）
- `not_store`: 駅・バス停・駅の事務室と空港やロビーのラウンジ・待合所
- `defunct_brand`: ブランドが無くなった店（サンクス・サークルK・am/pm・ココストア）
- `no_industry`: 分類から産業分類の中分類が決まらない行（川・橋などの地物を含む）
- `out_of_city`: 住所の区市町村と位置の区市町村が食い違う行
- `duplicate`: 別の行と同じ店の重複（まとめ先は `duplicate_of`）
- `low_confidence`: Overture のデータセットが確からしさが低いとした行
- `closed_signal`: Overture が閉店としているか、Web サイトのドメインを解決できないかトップページが 404・410 の行と、Foursquare 由来で Foursquare が閉店としている行
- `not_in_official_list`: 公式の店舗一覧が全店を載せているチェーンの名前なのに、一覧の店が近くに無い行（閉店した店か、位置のずれた二重の点）
- `out_of_scope`: 区市町村の公共施設一覧に載る土地（用地・市有地など）・公園・緑地・広場・駐車場・倉庫など、店舗データの範囲の外の施設
- `not_public`: 一般の客が入れない会社の中の売店・食堂の台帳の店

`out_of_scope` と `not_public` の行は、Overture の列が NULL です。
