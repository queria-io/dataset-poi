# アメリカの店舗

アメリカの店を 1 行 1 店で持つデータセットです。公的な一覧、各社の公式の店舗一覧、地図データを照合して作ります。今の範囲は、ニューヨーク市の飲食店と食料品店です。

## テーブル

| テーブル | 内容 |
| --- | --- |
| `places.places` | 1 行 1 店の表 |
| `places.place_source_ids` | 店と、出典での ID の対応 |
| `food.establishments` | 公的な一覧の 1 件ずつ。SNAP の登録が終わった店も含む |
| `food.source_files` | 公的な一覧を取得したファイル |

## 使い方

ニューヨーク市の飲食店の数を、区（郡）ごとに数える:

```sql
SELECT county, count(*) AS restaurants
FROM us_poi.places.places
WHERE publish_basis <> 'map_data' AND industry_code IN ('7224', '7225')
GROUP BY county
ORDER BY restaurants DESC;
```

市の一覧の番号（CAMIS）から店を探す:

```sql
SELECT p.*
FROM us_poi.places.place_source_ids AS s
JOIN us_poi.places.places AS p USING (poi_id)
WHERE s.source = 'nyc_restaurants' AND s.source_id = '50188755';
```

## 使うときの注意

- 店の数は `publish_basis <> 'map_data'` で絞って数えてください。地図データだけの行には、閉店した店や店でないものが多く含まれます
- `is_open` は、市の検査をまだ受けていない店のうち、ほかの出典に無い店でも NULL です。開店前の店のことがあります
- 食料品店の範囲は、州の食料品の免許を持つ店と SNAP の取扱店です。食料品を扱う薬局や量販店も載るので、`industry_code` で絞ってください
- 飲食店の行には、球場の売店や会社の食堂のように、市が別々に許可を出している店も 1 行ずつあります
- 照合は住所・名前・電話番号・位置の規則で行うので、誤りを含みます。決め手は `match_rule`、位置の差は `match_distance_m` で確かめられます

## 出典

| 一覧 | 範囲 | 配布元 |
| --- | --- | --- |
| `nyc_restaurants` | 市の検査の対象の飲食店 | [NYC Open Data](https://data.cityofnewyork.us/d/43nn-pn8j) |
| `ny_food_stores` | 州の免許を持つ食料品店 | [data.ny.gov](https://data.ny.gov/d/9a8c-vfzj) |
| `snap_retailers` | 連邦政府の SNAP の取扱店 | [USDA Food and Nutrition Service](https://www.fna.usda.gov/snap/retailer-locator/data) |

このほかに [Overture Maps](https://overturemaps.org/)、[AllThePlaces](https://www.alltheplaces.xyz/)、米国国勢調査局の郡の境界を、Queria の `overturemaps`・`alltheplaces`・`us_census` から読みます。利用条件はデータセットの説明にあります。

ビルドの手順は [CONTRIBUTING.md](CONTRIBUTING.md) にあります。
