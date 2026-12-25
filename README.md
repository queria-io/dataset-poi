# 営業中の店（統合 POI）

保健所の営業許可台帳と Overture Maps などを突き合わせた店舗・施設の統合データセット。設計は [design.md](docs/design.md)。

範囲は全国（`POI_PREFECTURES` で都道府県コードを絞れる）。台帳の無い区市町村も範囲に入り、公的な施設一覧・公式の店舗一覧・地図データの行を載せる。Queria に公開する表は `places.places`（出典のある店・施設の 1 行 1 店）と `places.landmarks`（ATM・駐車場・公園・寺社などの店でない場所と、バス停・湖沼・指定緊急避難場所、Wikidata の有名な場所）、`places.place_source_ids`（店・施設に対応する出典の ID）。ほかは公開しない作業用の表で、
`places.unverified_places` が区画が別の店に替わった台帳の店、`places.excluded_places` が載せなかった Overture の行と理由。

根拠（`publish_basis`）は registry（食品・環境衛生の台帳）/ public_facility_list（公的な施設一覧）/
official_store_list（AllThePlaces の公式の店舗）/ map_data（台帳・一覧に無い Overture の行）。
Web サイトが開くことと Overture の確からしさは根拠にせず、列として持つ。

## 使うときの注意

`places.places` の行は、保健所の台帳・公的な施設一覧・各社の公式の店舗一覧・地図データ（Overture Maps）のどれかに載っている店・施設です。
今も営業していることは保証しません。どの行も出典の時点の情報で、実際の営業の状況と合わないことがあります。

- 根拠の種類は `publish_basis` と `evidence` で、根拠の古さは `permit_age_years`（台帳の最新の許可日・確認日からの年数）で絞れます
- `publish_basis` が `map_data`（`status` が `map_only`）の行は、地図データに載っているだけの店です。台帳や一覧で営業を確かめておらず、
  ほかの根拠の行より閉店した店が混じりやすくなります。`is_open` は NULL です。営業の確かな店だけを使うときは、この行を除いてください
- `industry_code_source` が `overture` の行は、業種（`industry_code`・`category_group`）を地図データの分類から当てています。
  地図データの分類は誤りを含みます（店名が塾なのに薬局になっている行など）
- 店の台帳（食品の営業許可など）を読んだ区市町村は一部です。`city_registry_kinds` が NULL の区市町村では、飲食店などは公式の店舗一覧と地図データだけで載せていて、
  個人店の多くは `map_data` の行になります
- `existence_source_count` は、店を載せている独立した出典（台帳・一覧、公式の店舗一覧、Overture Maps、Foursquare OS Places）の数です。
  Foursquare が閉店とした店は `foursquare_closed_date` に日付が入ります。どちらも今の営業を保証しません
- 台帳は、廃業・廃止の届けが出た店を除いて配布されます。届けを出さずに閉めた店は残ります
- 誤りに気づいたら、queria.io のこのデータセットのページから通報してください

## 収録する出典と範囲

保健所の台帳と Overture Maps の施設データを突き合わせ、店・施設を 1 行 1 店で持つ表。
有効な営業許可を根拠にし、Overture Maps から位置・分類・電話番号・Web サイトを足した。
AllThePlaces（各社の公式サイトの店舗検索）にある店は、その ID とブランドを付けた。
Foursquare OS Places にある店は、その ID と、Foursquare が最後に確かめた日・閉店の日を付けた。店を載せている独立した出典の
数（existence_source_count）で、実在の裏付けの多さを比べられる。
公的な施設一覧（介護サービス事業所・障害福祉サービス等事業所・医療機関と薬局・学校・福祉施設・市区町村役場と公的集会施設・
認可保育所・児童館・区市町村の子育て施設と公共施設）も台帳と同じく芯にした。
店でない場所（ATM・駐車場・公園・寺社・史跡などの Overture Maps の行と、バス停・湖沼・指定緊急避難場所）は places.landmarks に載せた。
台帳・一覧に無い店は、Overture Maps の行を、店でないもの・閉店の手がかりがあるもの・重複を除いて載せた。
載せるのは、保健所の台帳・公的な施設一覧・各社の公式の店舗一覧・地図データ（Overture Maps）のどれかに載っている店です。
今も営業していることは保証しません。どの行も出典の時点の情報で、実際の営業の状況と合わないことがあります。根拠の種類
（publish_basis・evidence）と、台帳の最新の許可日・確認日からの年数（permit_age_years）で絞れます。地図データだけが根拠の行
（publish_basis が map_data）は、台帳や一覧で営業を確かめておらず、ほかの行より閉店した店が混じりやすくなります。
業種を地図データの分類から当てた行（industry_code_source が overture）は、業種に誤りを含みます。誤りに気づいたら、
queria.io のこのデータセットのページから通報してください。
どこまで載っていて、どこまで確かかは、品質レポート（https://queria.io/reports/queria/store-data-quality）で見られます。

範囲は全国の区市町村。公的な施設一覧・公式の店舗一覧・地図データはすべての区市町村にあり、店の台帳は一部の区市町村にだけある。
台帳を読んだ区市町村は city_registry_kinds 列が NULL でない行で判定できる。台帳の無い区市町村の飲食店などは、公式の店舗一覧と
地図データだけで載せている。
東京都の台帳は、23 区のうち中央区・新宿区・港区・台東区・品川区・江東区・世田谷区・渋谷区の食品の営業許可と、
都の台帳が収録する多摩・島しょの市町村（八王子市・町田市を除く）の食品の営業許可・届出と理容所・美容所・クリーニング所・旅館。
ほかの道府県は区市町村か都道府県が公開する食品の営業許可台帳で、福島・熊本・鹿児島・岐阜・沖縄・三重はほぼ全域、
ほかは大阪市・堺市・神戸市・札幌市・京都市など一部の市。

## English

A table that matches the health center registries with Overture Maps place data and holds shops and facilities at one row per shop. It is based on valid business permits, with location, category, phone number and website added from Overture Maps. Shops found in AllThePlaces (store locators on each company's official site) have its ID and brand. Shops found in Foursquare OS Places have its ID, the date Foursquare last confirmed the shop, and the date it closed. The number of independent sources that list a shop (existence_source_count) lets you compare how well its existence is supported. Public facility lists (long-term care service providers, disability welfare service providers, medical institutions and pharmacies, schools, welfare facilities, municipal offices and public meeting facilities, licensed nursery schools, children's centers, and child-care facilities and public facilities of cities, wards, towns and villages) are used as a core in the same way as the registries. Places that are not shops (Overture Maps rows such as ATMs, parking lots, parks, temples and shrines, and historic sites, as well as bus stops, lakes and designated emergency evacuation sites) are in places.landmarks. For shops not in a registry or list, Overture Maps rows are included, excluding rows that are not shops, rows with signs of closure, and duplicates. A shop is included if it appears in a health center registry, a public facility list, an official store list of a company, or map data (Overture Maps). The data does not guarantee that a shop is still open. Every row is information as of its source date and may differ from the actual business status. You can filter by the type of evidence (publish_basis, evidence) and by the number of years since the latest permit or confirmation date in the registry (permit_age_years). Rows supported only by map data (publish_basis is map_data) have not been confirmed as operating by a registry or list, and are more likely than other rows to include closed shops. Rows whose industry was inferred from the Overture Maps category (industry_code_source is overture) can contain industry errors. If you find an error, report it from this dataset's page on queria.io.

Coverage is the cities, wards, towns and villages nationwide. Public facility lists, official store lists and map data cover all municipalities, while shop registries exist only for some. You can tell which municipalities had a registry by rows where the city_registry_kinds column is not NULL. For restaurants and similar businesses in municipalities without a registry, rows come only from official store lists and map data.
The Tokyo registries cover food business permits for 8 of the 23 wards (Chuo, Shinjuku, Minato, Taito, Shinagawa, Koto, Setagaya and Shibuya), and, for the municipalities in the Tama and island areas that the Tokyo registry covers (excluding Hachioji and Machida), food business permits and notifications plus barbershops, beauty salons, cleaning facilities and inns.
For other prefectures, the registries are food business permit registries published by municipalities or prefectures: nearly all areas of Fukushima, Kumamoto, Kagoshima, Gifu, Okinawa and Mie, and some cities elsewhere such as Osaka, Sakai, Kobe, Sapporo and Kyoto.
