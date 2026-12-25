# 店として載せなかった施設

1 行が Overture Maps の行 1 つか、公的な施設一覧の施設 1 つです。`places.places` に載せなかった行を、除外の理由（`exclude_reason`）とともに収録します。対象は次の 2 種類です。

- `places.places` と同じ区市町村の、台帳と公的な施設一覧のどれとも対応の付かない Overture の行のうち、除外の理由のあるもの
- 店舗データの範囲の外の一覧の施設

除外の理由は次のとおりです。

- `unattended`: 人のいない設備（ATM・駐車場・証明写真機など）
- `not_store`: 駅・バス停・駅の事務室と空港やロビーのラウンジ・待合所
- `defunct_brand`: ブランドが無くなった店（サンクス・サークルK・am/pm・ココストア）
- `no_industry`: 分類から産業分類の中分類が決まらない行（川・橋などの地物を含む）
- `out_of_city`: 住所の区市町村と位置の区市町村が食い違う行
- `duplicate`: 別の行と同じ店の重複（まとめ先は `duplicate_of`）
- `low_confidence`: Overture のデータセットが確からしさが低いとした行
- `closed_signal`: Overture が閉店としているか、Web サイトのドメインを解決できないかトップページが 404・410 の行と、Foursquare 由来で Foursquare が閉店としている行
- `not_in_official_list`: 公式の店舗一覧が全店を載せているチェーンの名前なのに、一覧の店が近くに無い行（閉店した店か、位置のずれた二重の点）
- `out_of_scope`: 区市町村の公共施設一覧に載る土地（用地・市有地など）・公園・緑地・広場・駐車場・倉庫など、店舗データの範囲の外の施設
- `not_public`: 一般の客が入れない会社の中の売店・食堂の台帳の店

`out_of_scope` と `not_public` の行は、Overture の列が NULL です。

## English

Each row is one Overture Maps row or one facility from a public facility list. The table has the rows that were not put in `places.places`, with the reason for exclusion (`exclude_reason`). It covers two kinds of rows.

- Overture rows in the same municipalities as `places.places` that are matched with neither a registry nor a public facility list and that have a reason for exclusion
- Facilities in lists that are outside the scope of the shop data

The reasons for exclusion are as follows.

- `unattended`: unattended facilities (ATMs, parking lots, ID photo booths, and so on)
- `not_store`: stations, bus stops, station offices, and lounges and waiting rooms at airports and lobbies
- `defunct_brand`: shops of brands that no longer exist (Sunkus, Circle K, am/pm, and Coco Store)
- `no_industry`: rows whose category does not determine a middle-level industry classification (including features such as rivers and bridges)
- `out_of_city`: rows whose address municipality differs from the municipality of the location
- `duplicate`: duplicates of the same shop as another row (the row they were merged into is in `duplicate_of`)
- `low_confidence`: rows that the Overture dataset marked as low confidence
- `closed_signal`: rows that Overture marks as closed, whose website domain cannot be resolved, or whose top page returns 404 or 410, and Foursquare-derived rows that Foursquare marks as closed
- `not_in_official_list`: rows with the name of a chain whose official store list has every shop, but no shop in the list is nearby (a closed shop, or a duplicate point at a shifted location)
- `out_of_scope`: facilities outside the scope of the shop data, such as land (sites, municipal land), parks, green spaces, plazas, parking lots, and warehouses listed in municipal public facility lists
- `not_public`: shops in registries that are stalls and canteens inside companies and are not open to the general public

For rows of `out_of_scope` and `not_public`, the Overture columns are NULL.
