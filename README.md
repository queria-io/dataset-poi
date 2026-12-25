# 営業中の店（統合 POI）

保健所の営業許可台帳と Overture Maps などを突き合わせた店舗・施設の統合データセット。設計は [design.md](docs/design.md)。

範囲は全国（`POI_PREFECTURES` で都道府県コードを絞れる）。台帳の無い区市町村も範囲に入り、公的な施設一覧・公式の店舗一覧・地図データの行を載せる。Queria に公開する表は `places.places`（出典のある店・施設の 1 行 1 店）と `places.landmarks`（ATM・駐車場・公園・寺社などの店でない場所と、バス停・湖沼・指定緊急避難場所・AED、Wikidata の有名な場所）、`places.place_source_ids`（店・施設に対応する出典の ID）。ほかは公開しない作業用の表で、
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
