---
$schema: https://fdl.queria.io/schemas/table/v1.json
table: places.place_history
title:
  ja: 店・施設の履歴
  en: History of shops and facilities
description:
  ja: '1 行が、1 つの店・施設をある期間 `places.places` に載せていたときの状態です。`valid_from` から `valid_to`
    の前まで、この状態で載っていました。`valid_to` が NULL の行が今の状態です。


    - ある時刻に載っていた店の一覧は、`valid_from <= 時刻 and (valid_to is null or valid_to > 時刻)` で絞れます

    - 記録はこのデータセットのビルドごとで、店の実際の開業・閉店の日ではありません。突き合わせの規則を直したビルドでも、状態が変わることがあります

    - `poi_id` は、出典が ID を付け直したときや、別の出典の店と同じだと分かったときに変わります。同じ店でも前の ID が終わって新しい ID が始まるので、終わった
    ID の数を閉店の数、新しい ID の数を開業の数として数えないでください


    履歴の作り方の全文は、このテーブルのガイドにあります。'
  en: 'Each row is the state of one shop or facility while it was in `places.places`
    for a period. It was listed in this state from `valid_from` until just before
    `valid_to`. Rows where `valid_to` is NULL are the current state.


    - To list the shops that were listed at a given time, filter with `valid_from
    <= time and (valid_to is null or valid_to > time)`

    - Rows are recorded per build of this dataset, not on the actual dates a shop
    opened or closed. A build that changes the matching rules can also change states

    - `poi_id` changes when a source reissues its ids, or when the shop is matched
    to one from another source. The old id then ends and a new one starts for the
    same shop, so do not count ended ids as closings or new ids as openings


    The full description of how the history is made is in the guide for this table.'
topics:
- POI
- 店舗
- 履歴
columns:
- name: poi_id
  title: ID
  description:
    ja: places.places の poi_id
    en: poi_id of places.places
- name: valid_from
  title:
    ja: 載り始めた時刻
    en: Time first listed
  description:
    ja: この状態で載ったビルドの時刻
    en: Time of the build in which it was listed in this state
- name: valid_to
  title:
    ja: 終わった時刻
    en: End time of day
  description:
    ja: 状態が変わったか表から無くなったビルドの時刻。今の状態は NULL
    en: Time of the build in which the state changed or the item disappeared from
      the table. NULL for the current state
- name: name
  title:
    ja: 名称
    en: Name
- name: full_address
  title:
    ja: 住所
    en: Address
- name: city_code
  title:
    ja: 区市町村コード
    en: Municipality code
  description:
    ja: 地方公共団体コードの上 5 桁
    en: First 5 digits of the local government code
  entity: jp.city
- name: latitude
  title:
    ja: 緯度
    en: Latitude
  description:
    ja: 小数 6 桁に丸めた値
    en: Value rounded to 6 decimal places
- name: longitude
  title:
    ja: 経度
    en: Longitude
  description:
    ja: 小数 6 桁に丸めた値
    en: Value rounded to 6 decimal places
- name: industry_code
  title:
    ja: 業種（中分類）
    en: Industry (middle classification)
  description:
    ja: 日本標準産業分類の中分類のコード
    en: Japan Standard Industrial Classification intermediate group code
- name: industry_detail_code
  title:
    ja: 業種（細分類）
    en: Industry (detailed classification)
  description:
    ja: 日本標準産業分類の細分類のコード
    en: Japan Standard Industrial Classification detailed group code
- name: status
  title:
    ja: 状態
    en: Status
  description: confirmed / registry_only / closed / official_store / map_only
  dimension: categorical
---
# 店・施設の履歴

1 行が、1 つの店・施設をある期間 `places.places` に載せていたときの状態です。`valid_from` から `valid_to` の前まで、この状態で載っていました。`valid_to` が NULL の行が今の状態です。

- 名称・住所・区市町村・位置・業種・細分類・状態（`status`）のどれかが変わると、前の行を閉じて新しい行を足します
- `places.places` から無くなった店は、最後の行の `valid_to` が無くなったビルドの時刻になります
- ある時刻に載っていた店の一覧は、`valid_from <= 時刻 and (valid_to is null or valid_to > 時刻)` で絞れます
- 記録はこのデータセットのビルドごとで、店の実際の開業・閉店の日ではありません。突き合わせの規則を直したビルドでも、状態が変わることがあります
- `poi_id` は、出典が ID を付け直したときや、別の出典の店と同じだと分かったときに変わります。同じ店でも前の ID が終わって新しい ID が始まるので、終わった ID の数を閉店の数、新しい ID の数を開業の数として数えないでください。出典の地図の更新を取り込んだビルドでは、多くの店が一度に入れ替わります
- 2026-12-21 より前の行は、それまでに公開したこのデータセットのバージョンの `places` から作りました。最初の行は 2026-12-02 です
