---
$schema: https://queria.io/schemas/table/v1.json
table: places.match_candidate
title: 同じ店かを判定する組の候補
description: 1 行が組 1 つ。電話番号・名称・ローマ字のどれでも Overture と対応の付かなかった有効な台帳の店と、近くにある、どの台帳の店とも対応の付かない Overture の行の組。Overture の行は飲食店・飲食料品小売と分類の無いものに限る。23 区は 50m 以内で台帳の店ごとに近い順に 3 件まで、多摩・島しょは台帳の座標がずれていることが多いので 300m 以内で 10 件まで。名称・住所・分類を並べてあるので、このまま同じ店かの判定に渡せる。判定の結果で同じ店とされた組は、places.place で match_rule が ai の confirmed になる。
keywords:
  - 名寄せ
  - 飲食店
fields:
  - name: registry_poi_id
    title: 台帳の店の ID
    description: places.place か places.place_unverified（許可の古い店）の poi_id
  - name: overture_id
    title: Overture の GERS ID
  - name: city_code
    title: 市区町村コード
    description: 5 桁（検査数字なし）。台帳の所在地の市区町村
    semantic: {role: entity, name: city}
  - name: registry_name
    title: 台帳の名称
  - name: registry_address
    title: 台帳の住所
  - name: registry_business_types
    title: 台帳の業種
  - name: registry_location_is_coarse
    title: 台帳の座標が粗いか
    description: 台帳の座標が町字の代表点までなら真。距離はあてにならない
  - name: overture_name
    title: Overture の名称
  - name: overture_address
    title: Overture の住所
  - name: overture_basic_category
    title: Overture の基本カテゴリ
  - name: overture_industry_code
    title: Overture の産業分類（中分類）
  - name: distance_m
    title: 距離（m）
published: false
themes: [commerce_services]
---
