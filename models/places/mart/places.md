# 店・施設

1 行が 1 店・施設です。台帳・公的な一覧・公式の店舗一覧・地図データ（Overture Maps）のどれかに載っている店・施設を収録します。

- 今も営業していることは保証しません。どの行も出典の時点の情報で、実際の営業の状況と合わないことがあります
- 根拠の種類（`publish_basis`・`evidence`）と古さ（`permit_age_years`）で絞れます。地図データだけが根拠の行（`publish_basis` が `map_data`）は、台帳や一覧で営業を確認しておらず、ほかの行より閉店した店が混じりやすくなります
- 誤りは queria.io のこのデータセットのページから通報できます

根拠（`publish_basis`）は、次のいずれかです。

- 保健所の台帳: 食品の営業許可・届出と、多摩・島しょの理容所・美容所・クリーニング所・旅館
- 公的な施設一覧: 介護サービス事業所・医療機関と薬局・学校・認可保育所・児童館・区市町村の子育て施設と公共施設
- AllThePlaces（各社の公式サイトの店舗検索）
- 地図データ（Overture Maps）

台帳と一覧を軸に Overture Maps の施設と突き合わせ、状態（`status`）を付けています。

- `confirmed`: 台帳・一覧にあり、Overture と対応が付いた店
- `registry_only`: 台帳・一覧にあり、Overture に無い店
- `closed`: 期限切れの許可にだけ対応が付いた Overture の行
- `official_store`: 台帳・一覧に無く AllThePlaces の店と対応の付いた Overture の行と、Overture の行とも台帳・一覧の店とも対応の付かない AllThePlaces の店（位置・名称・分類は AllThePlaces の値）
- `map_only`: 台帳・一覧・AllThePlaces のどれにも無い Overture の行。店でないもの・閉店の手がかりがあるもの・重複は `places.excluded_places` に除きます

`is_open` は、出典の時点で営業しているとみなせる `confirmed`・`registry_only`・`official_store` で true です。`map_only` は NULL です。

範囲は全国の区市町村です。

- 店の台帳を読んだ区市町村は、`city_registry_kinds` が NULL でない行で判定できます
- 東京都は、23 区のうち中央区・港区・新宿区・台東区・江東区・品川区・世田谷区・渋谷区と、八王子市・町田市を除く多摩・島しょです
- ほかの道府県は、区市町村か都道府県が食品の営業許可台帳を公開しているところです（沖縄・鹿児島・熊本・岐阜・福島・三重などはほぼ全域、大阪府は大阪市・堺市・東大阪市・豊中市など）
- 台帳の無い区市町村の飲食店などは、公式の店舗一覧と地図データだけで収録しています
- 渋谷区の台帳は業種が空なので、飲食店営業以外の食品の許可（菓子製造業など）も入ります

## English

One row per shop or facility. The table includes shops and facilities that appear in a registry, a public facility list, an official store list, or map data (Overture Maps).

- Rows do not guarantee that a shop is still open. Every row is information as of its source date and may differ from the actual business status.
- You can filter by the type of evidence (`publish_basis`, `evidence`) and by age (`permit_age_years`). Rows supported only by map data (`publish_basis` is `map_data`) have not been confirmed as operating by a registry or list, and are more likely than other rows to include closed shops.
- Errors can be reported from this dataset's page on queria.io.

The basis (`publish_basis`) is one of the following.

- Health center registries: food business permits and notifications, and barbershops, beauty salons, cleaning facilities, and inns in the Tama and island areas
- Public facility lists: long-term care service providers, medical institutions and pharmacies, schools, licensed nursery schools, children's centers, and child-care facilities and public facilities of cities, wards, towns, and villages
- AllThePlaces (store locators on each company's official site)
- Map data (Overture Maps)

The registries and lists are the core, and they are matched with Overture Maps facilities to assign a status (`status`).

- `confirmed`: in a registry or list and matched with an Overture row
- `registry_only`: in a registry or list but not in Overture
- `closed`: an Overture row matched only with an expired permit
- `official_store`: an Overture row that is not in a registry or list but is matched with an AllThePlaces shop, or an AllThePlaces shop that is matched with neither an Overture row nor a registry or list shop (location, name, and category come from AllThePlaces)
- `map_only`: an Overture row that is in none of the registries, lists, or AllThePlaces. Rows that are not shops, rows with signs of closure, and duplicates are left out and put in `places.excluded_places`.

`is_open` is true for `confirmed`, `registry_only`, and `official_store`, which are regarded as open as of the source date. It is NULL for `map_only`.

The coverage is the cities, wards, towns, and villages nationwide.

- Municipalities whose shop registries were read can be identified by rows where `city_registry_kinds` is not NULL.
- In Tokyo, the registries cover 8 of the 23 wards (Chuo, Minato, Shinjuku, Taito, Koto, Shinagawa, Setagaya, and Shibuya), and the Tama and island areas excluding Hachioji and Machida.
- In other prefectures, they cover the places where the municipality or prefecture publishes a food business permit registry (nearly all areas of Okinawa, Kagoshima, Kumamoto, Gifu, Fukushima, and Mie, and in Osaka Prefecture, Osaka, Sakai, Higashiosaka, Toyonaka, and others).
- Restaurants and similar businesses in municipalities without a registry come only from official store lists and map data.
- The registry of Shibuya has no business type, so it also includes food permits other than restaurant business, such as confectionery manufacturing.
