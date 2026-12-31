# ビルドと更新

`.github/workflows/sync-us.yml` が、毎週土曜と、`us/` の変更を main に入れたときに作り直します。

## 構成

- `pipelines/food.py`: 6 つの公的な一覧を `data/food/` に取得する
- `models/food/`: 一覧を 1 つの形にそろえる
- `models/places/`: 一覧どうし、一覧と Overture・AllThePlaces、残った地図の行どうしの順に照合し、1 行 1 店にする
- `macros/match.sql`・`macros/pairs.sql`: 照合のキーと、同じ店とみなす条件
- `macros/area.sql`・`models/places/stg/stg_county.sql`: 範囲。地域を足すときは両方に足す。飲食以外の業種も載せる地域は `has_other_trades` に足す
- `models/places/intermediate/int_registered_business.sql`: サンフランシスコ市とシアトル市の事業者の一覧から、地図の店と一致するものを選ぶ。一覧にしか無い事業者は、自宅や個人の氏名を含むので、公開する表に入れない
- `macros/industry.sql`: 業種の語と産業分類（NAICS 2022）の対応

`food.establishments` だけは差分更新です。市・州・郡の一覧には営業中の店しか載らないので、消えた店を残すには前のビルドの行が要ります。

店の ID は一覧の番号から作ります。作り方を変えると ID が変わるので、変えないでください。

## ビルド

```bash
git clone https://github.com/queria-io/dataset-shared.git shared
uv sync
scripts/build.sh
```

`scripts/build.sh` は Queria に公開します。公開せずに確かめるときは、作業用のカタログを指定して `main.py` を実行します。

```bash
mkdir -p /tmp/us_poi/files
FDL_WORKING=/tmp/us_poi/work.sqlite FDL_DATA_PATH=/tmp/us_poi/files/ uv run python main.py
```
