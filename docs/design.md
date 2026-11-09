# dataset-poi の設計（v0）

## 目的

「今営業している店・施設」を 1 行 1 件で持つ表を作る。保健所の営業許可台帳を営業中かどうかの
根拠にし、Overture Maps の施設データから位置・分類・電話番号・Web サイトを足す。
Queria の Pro で読めるデータセット（visibility = premium）として出す。

## 範囲（v0）

- 地域: 東京都。台帳があるところから
  - 多摩（八王子市・町田市を除く）: metro_tokyo.hokenjo.food_establishment（都の台帳、電話番号あり）
  - 23 区のうち japan_facilities.food.permit に区の台帳があるところ（中央区・新宿区・港区・台東区・世田谷区・品川区・江東区・渋谷区）
- 業種: 全業種。公開するのは根拠のある行だけ（「公開する行」を参照）
  - 台帳のある業種: 食品の営業許可・届出のうち店のもの（飲食店営業と、コンビニ・スーパー・食料品の販売業・菓子製造業）。
    多摩・島しょは環境衛生施設台帳（metro_tokyo.hokenjo.sanitation_facility）の理容所・美容所・クリーニング所・旅館も
  - 公的な施設一覧のある業種: 介護サービス事業所・学校・認可保育所・児童館・区市町村の子育て施設と公共施設
  - 台帳・一覧の無い業種（医療・小売など）: AllThePlaces の店と対応の付いた Overture の行だけを公開し、
    ほかは非公開の places.place_unverified に残す

## 材料とライセンス

| 材料 | 使う列 | ライセンス |
| --- | --- | --- |
| 区・都の営業許可台帳（japan_facilities、metro_tokyo 経由） | 名称・所在地・電話番号・許可日・有効期限・座標 | 各自治体の利用規約（CC BY 4.0 など。行ごとに license 列） |
| 東京都の環境衛生施設台帳（metro_tokyo.hokenjo.sanitation_facility） | 施設名・所在地・建物名・電話番号・確認日・座標 | CC BY 4.0 |
| 介護サービス事業所（mhlw.kaigo.establishment） | 事業所名・所在地・電話番号・サービスの種類・座標 | 公共データ利用規約（JP-PDL 1.0） |
| 学校（nlftp.facility.school） | 学校名・所在地・学校分類・座標 | CC BY 4.0 |
| 認可保育所・児童館（metro_tokyo.childcare）、区市町村の子育て施設・公共施設（metro_tokyo.ods・hino.ods） | 施設名・所在地・電話番号・種別・座標 | CC BY 4.0 |
| Overture Maps places（overturemaps.places.place） | 位置・分類・電話番号・Web サイト・ブランド・GERS ID | CDLA-Permissive-2.0 / CC0-1.0 / Apache-2.0（Foursquare 由来は NOTICE を付ける） |
| AllThePlaces（alltheplaces.places） | チェーン店の位置・ブランド | CC0-1.0 |

OpenStreetMap 由来のデータは混ぜない。営業者（個人）の氏名・住所は台帳にあっても持たない。

## 突き合わせ

台帳の 1 許可と Overture の 1 行を対応させる。決めきれない組だけを最後に AI で判定する。

1. 電話番号: 正規化した番号が一致し、200m 以内
2. 名称: 全角英数字を半角に、法人格と記号・空白（全角空白を含む）を除いて小文字にした名称が、
   一方に他方が含まれ、200m 以内。台帳の座標が町字の代表点までのもの（粗いもの）は 800m 以内で完全一致に限る
3. 読み: 台帳の名称と Overture の名称をどちらもローマ字にして 2 と同じ比べ方をする（「銀座ひらやま」と「Ginza Hirayama」）
4. AI 判定: 1〜3 で対応の付かない台帳の行と、50m 以内にある対応の付かない Overture の行の組。
   名称・住所・分類を渡して同じ店かを答えさせる

## 公開する行

公開の places.place には、台帳・一覧・公式の店舗に載っているという根拠のある行だけを載せる（期限切れの許可にだけ
対応の付いた closed の行も、台帳の根拠を持つので載せる。is_open は偽）。根拠の種類（evidence / publish_basis）は次のどれか。

| 根拠 | 中身 |
| --- | --- |
| registry | 食品の営業許可・届出、環境衛生の台帳 |
| public_facility_list | 公的な施設一覧（介護サービス事業所・学校・認可保育所・児童館・区市町村の子育て施設と公共施設） |
| official_store_list | AllThePlaces（各社の公式サイトの店舗検索）の店 |
| user_report_verified | 利用者の報告を確かめたもの（まだ無い） |

根拠の無い Overture の行は非公開の places.place_unverified に残す。有効期限の無い台帳（都の台帳、世田谷区・品川区）は
閉店した店の許可が残るので、Overture と対応の付かない店（registry_only）は許可日（新規・更新・確認日）が直近 6 年以内の
ものだけを台帳の根拠に数え、それより古い店は registry_stale を付けて places.place_unverified に入れる。
台帳だけの飲食（産業分類 76・77 の registry_only）は、許可日が直近 3 年以内のものだけを台帳の根拠に数える。
理由は registry_stale_reason に持つ（food_over_years / no_expiry_over_years）。6 年と 3 年は仮の値で、dbt の変数
（registry_only_max_years / food_registry_only_max_years）にしてある。抜き取りで許可からの年数ごとの営業の割合を
測り、9 割を超える年数に決め直す。Web サイトが開くことと Overture の確からしさは、
抜き取りで実在する割合を測るまで根拠にせず、列として持つ。

公的な施設一覧は台帳と同じく一覧を芯にして Overture と突き合わせ、Overture に無い施設も registry_only として載せる。
同じ施設が別の一覧に名前の書き方を変えて載るので、同じ区市町村・同じ種類の一覧の行で 150m 以内にあり、名称の一方が
他方を含むものは 1 店にまとめる。区市町村の公共施設一覧には土地（用地・市有地など）と公園・緑地も載っているので、
名前で見分け、places.place_excluded に out_of_scope で残す。

## 飲食店営業の許可の扱い

- 同じ施設の売店・部門ごとの許可（動物園の売店、庭園の売店、作業所の部門）は、電話番号と住所（町名と番地）が同じで
  名称の頭の 4 文字以上が同じなら 1 店にまとめる
- カラオケ（名前か Overture の分類）は産業分類を 80（娯楽業）にする。作業所・大学・事業所・病院などの施設の中の食堂は
  産業分類を NULL、分類を「その他」にし、飲食の数に入れない（non_restaurant_kind）
- 同じ区画（建物名と号室か階まで同じ住所）に、後から別の店の新規の許可・届出が出た店は、閉店した見込みが高いので
  台帳を根拠に数えない（registry_replaced）。番地までの住所と建物名だけの住所は、同じ建物の別の区画のことがあるので見ない

## 重複のまとめ方

台帳の 1 店と AllThePlaces の 1 店を芯にして、対応する複数の Overture の行を 1 行にまとめる（int_overture_duplicate）。
芯の強さは 台帳の店と対応の付いた行 > AllThePlaces の店と対応の付いた行 > 確からしさの高い行 の順で、自分より強い相手にだけまとめる。

1. 台帳の店と同じ店とみなせる組なのに、振り分けでその店に取られなかった Overture の行
2. AllThePlaces の同じ店と対応の付いた Overture の行どうし
3. 芯の無い行どうし: 電話番号が同じで名称が同じ店のものとみなせて 200m 以内か、正規化した名称（支店名まで）が同じで 100m 以内

まとめた行は places.place_excluded に duplicate として残し、まとめ先の poi_id を duplicate_of に持たせる。

## 分類

- industry_code: 日本標準産業分類の中分類。台帳の店は業種から決める（旅館 75、理容所・美容所・クリーニング所 78、
  学校・幼稚園 81、介護サービス事業所・保育所・児童館 85、飲食店営業 76、弁当屋・仕出し屋 77、
  コンビニ・スーパー・そうざい店・食料品の販売業・菓子製造業 58）。
  台帳から決まらなければ Overture の分類（overturemaps.places.category）から当てる
- category_group: 地図で絞り込むための 15 の分類（macros/category_group.sql）。industry_code から決める。
  保育所・児童館は教育、公共施設一覧の施設は公共にする

## 1 行の決め方

| 状態 | 中身 | 営業中とみなすか |
| --- | --- | --- |
| confirmed | 有効な許可があり、Overture と対応が付いた | する |
| registry_only | 有効な許可があり、Overture に無い | する（位置は台帳の座標） |
| closed | 期限切れか廃止の許可にだけ対応が付いた Overture の行 | しない |
| official_store | 台帳と対応の付かない Overture の行のうち、AllThePlaces の店と対応の付いたもの | する |
| unverified | 台帳と対応の付かない Overture の行のうち、除外の理由が無く AllThePlaces とも対応の付かないもの。places.place_unverified に入る | 決めない（is_open は NULL） |

台帳・一覧と対応の付かない Overture の行のうち、次の行は載せずに places.place_excluded に理由を付けて残す。

| 理由 | 中身 |
| --- | --- |
| unattended | 人のいない設備（ATM・駐車場など） |
| no_industry | 分類から産業分類の中分類が決まらない |
| out_of_city | 住所の区市町村と位置の区市町村が食い違う |
| duplicate | 別の行と同じ店の重複 |
| low_confidence | Overture のデータセットが確からしさが低いとした |
| closed_signal | Overture が閉店としているか、Web サイトのドメインが引けないかトップページが 404・410（AllThePlaces に無い行） |
| out_of_scope | 区市町村の公共施設一覧の土地・公園・緑地・駐車場など（Overture の行ではなく一覧の施設） |

## 開業日

都の食品の台帳の新規の許可日と、環境衛生の台帳の確認日・許可日のうち一番古いものを opened_on に持つ。根拠は
opened_on_basis。営業者が替わったときも新規の許可になるので、今の営業者が開けた日になる。更新の許可を持つ店は
新規の許可日が台帳に残っていないので NULL にする。

台帳が一部の期間しか載せていない区（中央区は 2021 年 6 月以降の許可だけ）は、unverified のうち
Overture の確からしさが高い行を営業中とみなす扱いを区ごとに決める。

## 測り方

- 正しさ: 区市ごとに抜き取り、営業中・閉店・重複を公式サイトや店の SNS で確かめる（口コミ・地図サイトは使わない）。
  営業中とみなした行のうち実在する割合と、実在する店のうち拾えた割合
- 網羅: 台帳の有効な許可のうち、表に入った割合
- 桁の確認: 令和 3 年経済センサス（区市別の宿泊業・飲食サービス業の事業所数）と比べて 0.8〜1.3 倍に収まるか。
  全業種は、区市町村・産業中分類別の民営事業所数（東京都総務局の第 20 表）と中分類ごとに比べる（scripts/coverage.py --cities）

試作（2026-10-27、中央区）: 有効な飲食店営業の許可 3,651 件のうち、1・2 で Overture と対応が付いたのは 1,958 件（54%）。
