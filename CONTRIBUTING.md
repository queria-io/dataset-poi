# ビルドと更新

データセットの概要は [README.md](README.md) にあります。ここにはこのリポジトリでデータセットをビルド・更新する手順を書きます。

## 構成

- `us/`: アメリカの店舗のデータセット（`us_poi`）。別に作るので、`us/.tabledoc-export` を置いて、直下の `tabledoc` の読む範囲から外す。国のフォルダを足すときも同じファイルを置く
- `profiles.yml`: 材料の公開データセットを読むだけで ATTACH する。他のデータセットの表は raw とみなし、stg で読む（dataset-shared の README「層の切り方」）
  - 範囲: 環境変数 `POI_PREFECTURES`（カンマ区切りの都道府県コード、既定の `all` は全国）。`macros/poi_area.sql` が範囲の区域・区市町村・外接矩形を作る
- `models/places/raw/`: ファイルを読むモデル
  - `raw_overture_history`: 配布元の S3 に残っている Overture の前のリリースから、範囲の都道府県の外接矩形の点を読む。S3 に届かない手元では `POI_OVERTURE_HISTORY=0` で読まない
  - `raw_alltheplaces_extra`: `data/alltheplaces_extra/` に置いた AllThePlaces のスパイダーの出力（`scrapy crawl -O` の GeoJSON）
- `models/places/stg/`: 材料から範囲の都道府県の行を取り出す
  - `stg_registry`: 台帳と公的な施設一覧を 1 つの形にする。東京都は `japan_facilities.food.permit`（23 区）、`pref_tokyo.public_health_centers.food_establishments` と `pref_tokyo.public_health_centers.sanitation_facilities`（多摩・島しょ）。
    ほかの道府県は `japan_facilities.food.permit` のうち、区市町村か都道府県が自分の区域について公開した行（住所の無い一覧と「市内一円」の行は読まない）。全国の `mhlw.food.permits` と `sanitation.registry.facilities`。
    公的な施設一覧（`registry_kind = facility_list`）は `mhlw.long_term_care.establishments`・`mhlw.medical_facilities.facilities`・`mhlw.disability_welfare.establishments`・`nlftp.facility.*`・`etsuran.real_estate.broker`、`municipal_public_facility`、東京都だけ `pref_tokyo.childcare`・`municipal_preschool`
  - `stg_overture`: `overturemaps.places.place`（範囲の prefecture_code）と `overturemaps.places.categories`
  - `stg_alltheplaces`: `alltheplaces.places.place` と `raw_alltheplaces_extra` のうち、範囲の都道府県の本土の区市町村に入る行
  - `stg_brand_operator`: AllThePlaces のブランドの Wikidata の項目から運営会社の法人番号をたどる
  - `stg_foursquare`・`stg_wikidata`・`stg_landmark_list`・`stg_municipality`・`stg_station_name`
- `models/places/intermediate/int_*_lookup.py`（dbt の Python モデル）と `pipelines/lookup.py`・`pipelines/normalize.py`: 名称・住所・電話番号の正規化とローマ字化。都道府県ごとに、その都道府県の区市町村名と駅名で設定し直し、値ごとに 1 度だけ計算する。`int_registry`・`int_overture`・`int_alltheplaces`・`int_overture_history` が材料の行に結合する
- `models/places/intermediate/` の `int_*`: 突き合わせ（公開しない）
  - `int_registry_establishment`: 台帳の許可を店ごとにまとめる
  - `int_candidate_pair`: 同じ店かもしれない組を作り、電話番号・住所・名称・ローマ字を比べる
  - `int_registry_match`: 同じ店とみなす組を決め、1 つの Overture の行を取り合う店を振り分ける
  - `int_alltheplaces_match`: Overture の行と AllThePlaces の店の対応
  - `int_overture_store`: 範囲の都道府県の Overture の行と、行だけで決まる除外の理由
  - `int_overture_duplicate`: 台帳の店・AllThePlaces の店・別の Overture の行と同じ店の重複
  - `int_overture_disposition`: 台帳と対応の付かない Overture の行を map_only にするか、除外の理由
  - `int_alltheplaces_registry` / `int_alltheplaces_only`: Overture の行と対応の付かない AllThePlaces の店を、台帳・一覧の店に当てるか、公式の店舗一覧だけを根拠にした新しい行にする
- `models/places/intermediate/int_place_all`: `places` と `unverified_places` を合わせた表。根拠の列（`evidence`・`publish_basis`）を付ける
- `models/places/mart/`: `places`・`landmarks`・`place_source_ids`（公開）、`unverified_places`・`excluded_places`
- `macros/category_group.sql`: 産業分類の中分類から利用者向けの分類（category_group）を決める
- `scripts/check_websites.py`: 営業中の行の Overture の Web サイトが開くかを確かめ、`reference/places/website_check.jsonl` に書き足す。
  `--cities` で区市町村を絞ると、台帳と対応の付かない Overture の行も確かめる（map_only と closed_signal の判定に使う）
- `scripts/snapshot_history.py`: 台帳の許可と、Overture と対応の付いた行を `reference/history` に控える。台帳と Overture の過去の版は Queria にも配布元にもほとんど残らないので、次の版と比べるにはビルドのたびに控えておく
- `scripts/coverage.py`: 手元でビルドした表を区市町村ごとに数え、経済センサスと比べる（分母の表は東京都の区市町村だけ）。`--cities` で全業種の表
  （状態 × 分類、中分類ごとのセンサス比、除外の理由、開業日）も出す

## ビルド

```bash
uv sync
bash scripts/build.sh
```

`scripts/build.sh` は Queria に公開する。突き合わせの規則を直すあいだは、手元の DuckDB のファイルにビルドして確かめる。
Queria には何も書かない。プロファイルはリポジトリの外に置く。

リポジトリの `profiles.yml` を `<dir>/profiles.yml` に写し、`path` を `<dir>/poi.duckdb` に変えて、作業場（`FDL_WORKING`）の ATTACH を消す。
材料のデータセットの ATTACH は残す。Python モデルが `pipelines` を読むので `PYTHONPATH=.` を付ける。

```bash
export POI_PREFECTURES=13 POI_OVERTURE_HISTORY=0 PYTHONPATH=.
DBT_PROFILES_DIR=<dir> uv run dbt build
PYTHONPATH=. uv run python scripts/check_websites.py <dir>/poi.duckdb --cities 13212
DBT_PROFILES_DIR=<dir> uv run dbt build -s int_website_check+
PYTHONPATH=. uv run python scripts/coverage.py <dir>/poi.duckdb --cities 13212
```
