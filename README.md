# dataset-poi

保健所の営業許可台帳と Overture Maps などを突き合わせた店舗・施設の統合データセット。設計は [docs/design.md](docs/design.md)。

範囲は全国（`POI_PREFECTURES` で都道府県コードを絞れる）。台帳の無い区市町村も範囲に入り、公的な施設一覧・公式の店舗一覧・地図データの行を載せる。Queria に公開する表は `places.place`（出典のある店・施設の 1 行 1 店）だけ。ほかは公開しない作業用の表で、
`places.place_unverified` が区画が別の店に替わった台帳の店、`places.place_excluded` が載せなかった Overture の行と理由、
`places.match_candidate` が AI に判定させる組の候補。

根拠（`publish_basis`）は registry（食品・環境衛生の台帳）/ public_facility_list（公的な施設一覧）/
official_store_list（AllThePlaces の公式の店舗）/ map_data（台帳・一覧に無い Overture の行）。
Web サイトが開くことと Overture の確からしさは根拠にせず、列として持つ。

## 使うときの注意

`places.place` の行は、保健所の台帳・公的な施設一覧・各社の公式の店舗一覧・地図データ（Overture Maps）のどれかに載っている店・施設です。
今も営業していることは保証しません。どの行も出典の時点の情報で、実際の営業の状況と合わないことがあります。

- 根拠の種類は `publish_basis` と `evidence` で、根拠の古さは `permit_age_years`（台帳の最新の許可日・確認日からの年数）で絞れます
- `publish_basis` が `map_data`（`status` が `map_only`）の行は、地図データに載っているだけの店です。台帳や一覧で営業を確かめておらず、
  ほかの根拠の行より閉店した店が混じりやすくなります。`is_open` は NULL です。営業の確かな店だけを使うときは、この行を除いてください
- `industry_code_source` が `ai` の行は、業種（`industry_code`・`category_group`）を AI が店名・地図データの分類・
  Web サイトの URL から付けました。飲食の細分類（`food_kind`）は、どの行も AI が付けたものです。どちらも誤りを含みます
- 店の台帳（食品の営業許可など）を読んだ区市町村は一部です。`city_registry_kinds` が NULL の区市町村では、飲食店などは公式の店舗一覧と地図データだけで載せていて、
  個人店の多くは `map_data` の行になります
- 台帳は、廃業・廃止の届けが出た店を除いて配布されます。届けを出さずに閉めた店は残ります
- 誤りに気づいたら、queria.io のこのデータセットのページから通報してください

## 構成

- `pipelines/sources.py`: 材料を `queria.connect()` で読み、`data/sources/*.parquet` に落とす
  - 範囲: 環境変数 `POI_PREFECTURES`（カンマ区切りの都道府県コード、既定の `all` は全国）
  - 台帳: 東京都は `japan_facilities.food.permit`（23 区）、`metro_tokyo.hokenjo.food_establishment` と `metro_tokyo.hokenjo.sanitation_facility`（多摩・島しょ）。
    ほかの道府県は `japan_facilities.food.permit` のうち、区市町村か都道府県が自分の区域について公開した行（住所の無い一覧と「市内一円」の行は読まない）
  - 公的な施設一覧: `mhlw.kaigo.establishment`、`mhlw.iryo_joho_net.facility`（医療機関・薬局）、`nlftp.facility.school`、東京都だけ `metro_tokyo.childcare`、`metro_tokyo.ods` と `hino.ods` の子育て施設・公共施設。`mlit.license.real_estate_broker`（宅地建物取引業者の法人の本店）が Queria に公開されていれば、範囲の都道府県の行を同じく足す
    台帳と同じ表（registry.parquet）に `registry_kind = facility_list` で入れ、台帳と同じく Overture と突き合わせる
  - Overture: `overturemaps.places.place`（範囲の prefecture_code）と `overturemaps.places.category`
  - AllThePlaces: `alltheplaces.places.place`（範囲の都道府県の本土の区市町村に入る行）。`data/alltheplaces_extra/` に AllThePlaces のスパイダーの出力（`scrapy crawl -O` の GeoJSON）を置くと、同じ形にして足す
- `pipelines/normalize.py`: 名称・住所・電話番号の正規化とローマ字化。都道府県ごとに、その都道府県の区市町村名と駅名で設定し直し、値ごとに 1 度だけ計算して表に結合する
- `models/places/intermediate/`: 突き合わせ
  - `int_registry_establishment`: 台帳の許可を店ごとにまとめる
  - `int_candidate_pair`: 同じ店かもしれない組を作り、電話番号・住所・名称・ローマ字を比べる
  - `int_registry_match`: 同じ店とみなす組を決め、1 つの Overture の行を取り合う店を振り分ける
  - `int_alltheplaces_match`: Overture の行と AllThePlaces の店の対応
  - `int_overture_store`: 範囲の都道府県の Overture の行と、行だけで決まる除外の理由
  - `int_overture_duplicate`: 台帳の店・AllThePlaces の店・別の Overture の行と同じ店の重複
  - `int_overture_disposition`: 台帳と対応の付かない Overture の行を map_only にするか、除外の理由
  - `int_alltheplaces_registry` / `int_alltheplaces_only`: Overture の行と対応の付かない AllThePlaces の店を、台帳・一覧の店に当てるか、公式の店舗一覧だけを根拠にした新しい行にする
- `models/places/intermediate/int_place_all`: `place` と `place_unverified` を合わせた表。根拠の列（`evidence`・`publish_basis`）を付ける
- `models/places/mart/`: `place`・`place_unverified`・`place_excluded`・`match_candidate`
- `macros/category_group.sql`: 産業分類の中分類から利用者向けの分類（category_group）を決める
- `models/places/intermediate/int_ai_match`: `match_candidate` の組を AI が同じ店と判定した対応。`place` に足す
- `scripts/ai_judge.py`: `match_candidate` の組を Cloudflare Workers AI（cf CLI）で判定し、`reference/places/ai_judgment.jsonl` に書き足す。入力のハッシュで判定済みの店を飛ばす
- `models/places/intermediate/int_ai_category`: AI が付けた店の業種。台帳の無い店と、台帳の業種が業態を表さない店（一般飲食店・細分の無い飲食店営業・業種の空の台帳）の `industry_code`・`category_group` を置き換え、飲食の細分類（`food_kind`）を付ける
- `scripts/ai_category.py`: 台帳の無い店と台帳の業種が飲食店営業か空の店に、Cloudflare Workers AI（cf CLI）で業種を付け、`reference/places/ai_category.jsonl` に書き足す。入力のハッシュで判定済みの店を飛ばす
- `scripts/check_websites.py`: 営業中の行の Overture の Web サイトが開くかを確かめ、`reference/places/website_check.jsonl` に書き足す。
  `--cities` で区市町村を絞ると、台帳と対応の付かない Overture の行も確かめる（map_only と closed_signal の判定に使う）
- `scripts/snapshot_history.py`: 台帳の許可と、Overture と対応の付いた行を `reference/history` に控える。台帳と Overture の過去の版は Queria にも配布元にもほとんど残らないので、次の版と比べるにはビルドのたびに控えておく
- `pipelines/overture_history.py`: 配布元に残っている Overture の前のリリースから、範囲の都道府県の点を取る。ファイル名に範囲の都道府県コードを入れるので、範囲を変えると取り直す
- `scripts/coverage.py`: 手元でビルドした表を区市町村ごとに数え、経済センサスと比べる（分母の表は東京都の区市町村だけ）。`--cities` で全業種の表
  （状態 × 分類、中分類ごとのセンサス比、除外の理由、開業日）も出す

## ビルド

```bash
uv sync
bash scripts/build.sh
```

`scripts/build.sh` は Queria に公開する。突き合わせの規則を直すあいだは、手元の DuckDB のファイルにビルドして確かめる。
Queria には何も書かない。プロファイルはリポジトリの外に置く。

```yaml
# <dir>/profiles.yml
poi:
  target: local
  outputs:
    local:
      type: duckdb
      path: <dir>/poi.duckdb
      threads: 4
      extensions: [spatial]
```

```bash
uv run python -c "from pipelines.sources import download_sources; download_sources()"
DBT_PROFILES_DIR=<dir> uv run dbt build
PYTHONPATH=. uv run python scripts/check_websites.py <dir>/poi.duckdb --cities 13212
DBT_PROFILES_DIR=<dir> uv run dbt build -s int_website_check+
PYTHONPATH=. uv run python scripts/coverage.py <dir>/poi.duckdb --cities 13212
```

AI の判定は費用がかかるので、ビルドとは別に回す。判定したら dbt をもう一度回すと `place` に入る。

```bash
CLOUDFLARE_ACCOUNT_ID=<アカウント ID> PYTHONPATH=. uv run python scripts/ai_judge.py <dir>/poi.duckdb --cities 13102 --max-yen 500
```
