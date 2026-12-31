# アメリカの店舗

アメリカの店を 1 行 1 店で持つデータセットです。公的な一覧、各社の公式の店舗一覧、地図データを照合して作ります。今の範囲は、ニューヨーク市・ロサンゼルス郡・サンフランシスコ市・シアトル市の飲食店と食料品店と、サンフランシスコ市とシアトル市の小売・美容・クリーニング・自動車修理・歯科です。

## テーブル

| テーブル | 内容 |
| --- | --- |
| `places.places` | 1 行 1 店の表 |
| `places.place_source_ids` | 店と、出典での ID の対応 |
| `food.establishments` | 飲食店と食料品店の公的な一覧の 1 件ずつ。SNAP の登録が終わった店も含む |
| `food.source_files` | 公的な一覧を取得したファイル |

## 使い方

ニューヨーク市の飲食店の数を、区（郡）ごとに数える:

```sql
SELECT county, count(*) AS restaurants
FROM us_poi.places.places
WHERE state_code = '36' AND publish_basis <> 'map_data' AND industry_code IN ('7224', '7225')
GROUP BY county
ORDER BY restaurants DESC;
```

サンフランシスコ市の飲食以外の店を、産業分類ごとに数える:

```sql
SELECT industry_code, count(*) AS stores
FROM us_poi.places.places
WHERE county_code = '06075' AND publish_basis <> 'map_data' AND industry_code NOT IN ('7223', '7224', '7225', '4451', '4452', '3118')
GROUP BY industry_code
ORDER BY stores DESC;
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
- ロサンゼルス郡のロングビーチ市・パサデナ市・バーノン市は、市が自分で衛生の許可を出すので郡の一覧に載りません。この 3 市の飲食店は、公的な一覧では数えられません
- サンフランシスコ市の小売・美容・クリーニング・自動車修理・歯科と、シアトル市のすべての業種は、市の事業者の一覧と地図データの両方にある店を `registry` にします。一覧は自宅や事務所も含み、業種も本人の申告なので、一覧だけの事業者は載せていません。歯科は、一覧と地図で名前が違うことが多く、少なめになります。画廊・卸・ショッピングモールは対象にしていません
- シアトル市の事業者の一覧には座標が無いので、位置は公式の店舗一覧か地図データの値です。移動販売の店はほとんど載りません
- `is_open` は、ニューヨーク市の検査をまだ受けていない店のうち、ほかの出典に無い店でも NULL です。開店前の店のことがあります
- 食料品店の範囲は、州の食料品の免許か、郡や市の許可を持つ店と、SNAP の取扱店です。食料品を扱う薬局や量販店も載るので、`industry_code` で絞ってください
- 飲食店の行には、球場の売店や会社の食堂のように、市や郡が別々に許可を出している店も 1 行ずつあります
- 照合は住所・名前・電話番号・位置の規則で行うので、誤りを含みます。決め手は `match_rule`、位置の差は `match_distance_m` で確かめられます

## 出典

| 一覧 | 範囲 | 配布元 |
| --- | --- | --- |
| `nyc_restaurants` | 市の検査の対象の飲食店 | [NYC Open Data](https://data.cityofnewyork.us/d/43nn-pn8j) |
| `ny_food_stores` | 州の免許を持つ食料品店 | [data.ny.gov](https://data.ny.gov/d/9a8c-vfzj) |
| `la_food_facilities` | 郡の許可を持つ飲食店と食料品店（四半期ごとに更新） | [County of Los Angeles Enterprise GIS](https://egis-lacounty.hub.arcgis.com/search?q=Environmental%20Health%20Restaurant%20and%20Market%20Inventory)（[利用条件](https://egis-lacounty.hub.arcgis.com/pages/terms-of-use)） |
| `sf_businesses` | 市に登録された事業所のうち、飲食店か食料品店の許可を持つものと、地図の小売・美容・クリーニング・自動車修理・歯科の店と一致するもの | [DataSF](https://data.sf.gov/d/g8m3-pdis) |
| `seattle_businesses` | 市の事業免許を持つ市内の事業者のうち、地図の店と一致するもの | [Seattle Open Data](https://data.seattle.gov/d/wnbq-64tb) |
| `snap_retailers` | 連邦政府の SNAP の取扱店 | [USDA Food and Nutrition Service](https://www.fna.usda.gov/snap/retailer-locator/data) |

このほかに [Overture Maps](https://overturemaps.org/)、[AllThePlaces](https://www.alltheplaces.xyz/)、米国国勢調査局の郡と市の境界を、Queria の `overturemaps`・`alltheplaces`・`us_census` から読みます。利用条件はデータセットの説明にあります。

ビルドの手順は [CONTRIBUTING.md](CONTRIBUTING.md) にあります。
