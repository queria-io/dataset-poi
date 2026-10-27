# dataset-poi

保健所の営業許可台帳と Overture Maps などを突き合わせた店舗・施設の統合データセット。設計は [docs/design.md](docs/design.md)。

v0 は東京都の飲食店営業。`places.place` が 1 行 1 店の表で、`places.match_candidate` が AI に判定させる組の候補。

## 構成

- `pipelines/sources.py`: 材料を `queria.connect()` で読み、`data/sources/*.parquet` に落とす
  - 台帳: `japan_facilities.food.permit`（23 区）、`metro_tokyo.hokenjo.food_establishment`（多摩・島しょ）
  - Overture: `overturemaps.places.place`（prefecture_code = 13）と `overturemaps.places.category`
  - AllThePlaces: `alltheplaces.places.place`（東京都の本土の区市町村に入る行）
- `pipelines/normalize.py`: 名称・住所・電話番号の正規化とローマ字化。値ごとに 1 度だけ計算して表に結合する
- `models/places/intermediate/`: 突き合わせ
  - `int_registry_establishment`: 台帳の許可を店ごとにまとめる
  - `int_candidate_pair`: 同じ店かもしれない組を作り、電話番号・住所・名称・ローマ字を比べる
  - `int_registry_match`: 同じ店とみなす組を決め、1 つの Overture の行を取り合う店を振り分ける
  - `int_alltheplaces_match`: Overture の行と AllThePlaces の店の対応
- `models/places/mart/`: `place` と `match_candidate`
- `models/places/intermediate/int_ai_match`: `match_candidate` の組を AI が同じ店と判定した対応。`place` に足す
- `scripts/ai_judge.py`: `match_candidate` の組を Cloudflare Workers AI（cf CLI）で判定し、`reference/places/ai_judgment.jsonl` に書き足す。入力のハッシュで判定済みの店を飛ばす
- `scripts/check_websites.py`: 営業中の行の Overture の Web サイトが開くかを確かめ、`reference/places/website_check.jsonl` に書き足す
- `scripts/snapshot_history.py`: 台帳の許可と、Overture と対応の付いた行を `reference/history` に控える。台帳と Overture の過去の版は Queria にも配布元にもほとんど残らないので、次の版と比べるにはビルドのたびに控えておく
- `pipelines/overture_history.py`: 配布元に残っている Overture の前のリリースから、東京都の点を取る
- `scripts/coverage.py`: 手元でビルドした表を区市町村ごとに数え、経済センサスと比べる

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
PYTHONPATH=. uv run python scripts/coverage.py <dir>/poi.duckdb
```

AI の判定は費用がかかるので、ビルドとは別に回す。判定したら dbt をもう一度回すと `place` に入る。

```bash
CLOUDFLARE_ACCOUNT_ID=<アカウント ID> PYTHONPATH=. uv run python scripts/ai_judge.py <dir>/poi.duckdb --cities 13102 --max-yen 500
```
