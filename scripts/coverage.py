"""手元でビルドした places.place を区市町村ごとに数え、経済センサスの事業所数と比べる。

    PYTHONPATH=. uv run python scripts/coverage.py <ビルドした DuckDB のファイル>

1 つ目の表: 状態ごとの件数（confirmed / registry_only / closed / unverified）と台帳の網羅率
（有効な許可のある店のうち、Overture と対応が付いた confirmed の割合）

2 つ目の表: 経済センサスとの比
- 分母: 令和 3 年経済センサス‐活動調査 第 9-1A 表「産業（小分類）別全事業所数」の中分類 76（飲食店）と
  77（持ち帰り・配達飲食サービス業）の合計。宿泊業（75）は入れない。e_stat.economic_census は
  区市町村別では大分類（M = 宿泊業，飲食サービス業）までしか無いので、e-Stat の表から東京都の行を
  抜き出した reference/census/economic_census_2021_accommodation_food.csv を読む
- 分子: 営業中とみなした行（confirmed + registry_only）のうち、飲食店・持ち帰りに当たるもの（food_service）。
  次に当たる行は分けて数え、分子から除く。上から順に当てはめる
  - institution: 給食施設・事業所や学校・病院・福祉施設の中の食堂や売店（業種が集団給食か、名前に給食・食堂の
    ある施設名が入る）
  - convenience: コンビニ（Overture の分類が convenience_store、業種がコンビニ、名前がコンビニのチェーン）
  - supermarket_deli: スーパー・百貨店の惣菜や売り場の許可（Overture の分類がスーパー・食品店・百貨店、
    業種がそうざい店、名前がスーパーのチェーンや売り場の名前）
  - other_category: Overture の分類が飲食店・持ち帰り（産業分類の中分類 76・77）以外（ホテル・カラオケなど）
  - unknown_type: Overture と対応が無く、台帳に業種も無い（渋谷区の registry_only）。飲食店かどうか決められない
- 閉店の手がかり（place.closure_signal）が 1 つ以上立った営業中の行の数（open_with_signal）と、手がかりの立った
  飲食店・持ち帰りの行を除いたときの比（food_service_without_signal_per_census）。手がかりだけでは閉店扱いにしない

ビルドの一部ではない。公開するものは何も書かない。
"""

import sys

import duckdb

CENSUS = "reference/census/economic_census_2021_accommodation_food.csv"

COVERAGE = """
with counts as (
    select
        p.city_code,
        any_value(r.city_name) as city_name,
        count(*) filter (where status = 'confirmed') as confirmed,
        count(*) filter (where status = 'registry_only') as registry_only,
        count(*) filter (where status = 'closed') as closed,
        count(*) filter (where status = 'unverified') as unverified
    from places.place as p
    left join (select distinct city_code, city_name from places.int_registry_establishment) as r using (city_code)
    group by all
)
select
    city_code,
    city_name,
    confirmed,
    registry_only,
    closed,
    unverified,
    round(100.0 * confirmed / nullif(confirmed + registry_only, 0), 1) as matched_pct
from counts
order by city_code
"""

CHAINS = {
    "convenience": "セブンイレブン|セブン-イレブン|ローソン|ファミリーマート|ミニストップ|デイリーヤマザキ|ヤマザキデイリー"
    "|ニューデイズ|newdays|ポプラ|セイコーマート|サークルk|サンクス|スリーエフ|ナチュラルローソン|まいばすけっと",
    # 名前の頭がスーパー・百貨店の名前のものだけ。「〇〇 イオンモール多摩平の森店」のようなテナントは含めない
    "supermarket": "^(株式会社|（株）|\\(株\\))?[ 　]*(マルエツ|いなげや|イトーヨーカドー|イトーヨーカ堂|西友|サミット|オーケー"
    "|成城石井|ヤオコー|ピーコック|東急ストア|京王ストア|オリンピック|コープ|生活協同組合|三徳|文化堂|ベルク|業務スーパー"
    "|イオン|マックスバリュ|ダイエー|紀ノ国屋|明治屋|髙島屋|高島屋|三越|伊勢丹|大丸|西武|東急百貨店|小田急百貨店|京王百貨店)",
    "section": "惣菜|そうざい|デリカ|精肉|鮮魚|青果|売場|売り場|食品館|食品売",
    # 「麻辣大学」のような店名に当たるので、大学は食堂・生協と組みのときだけ見る
    "institution": "給食|社員食堂|職員食堂|学生食堂|学食|病院|クリニック|老人ホーム|介護|保育|幼稚園|小学校|中学校"
    "|高等学校|高校|大学.*(食堂|生協)|福祉|デイサービス",
}

CLASSIFIED = f"""
select
    p.city_code,
    p.closure_signal,
    case
        when coalesce(p.business_types, '') like '%給食%'
            or regexp_matches(p.name, '{CHAINS["institution"]}') then 'institution'
        when p.basic_category = 'convenience_store'
            or coalesce(p.business_types, '') like '%コンビニ%'
            or regexp_matches(lower(p.name), '{CHAINS["convenience"]}') then 'convenience'
        when p.basic_category in ('supermarket', 'grocery_store', 'department_store', 'food_and_beverage_store',
                                  'warehouse_club_store')
            or coalesce(p.business_types, '') like '%そうざい%'
            or regexp_matches(p.name, '{CHAINS["supermarket"]}')
            or regexp_matches(p.name, '{CHAINS["section"]}') then 'supermarket_deli'
        when p.industry_code is not null and p.industry_code not in ('76', '77') then 'other_category'
        when p.overture_id is null and p.business_types is null then 'unknown_type'
        else 'food_service'
    end as kind
from places.place as p
where p.is_open
"""

CENSUS_RATIO = f"""
with kinds as (
    select
        city_code,
        count(*) as open,
        count(*) filter (where kind = 'food_service') as food_service,
        count(*) filter (where kind = 'institution') as institution,
        count(*) filter (where kind = 'convenience') as convenience,
        count(*) filter (where kind = 'supermarket_deli') as supermarket_deli,
        count(*) filter (where kind = 'other_category') as other_category,
        count(*) filter (where kind = 'unknown_type') as unknown_type,
        count(*) filter (where closure_signal is not null) as open_with_signal,
        count(*) filter (where kind = 'food_service' and closure_signal is not null) as food_service_with_signal
    from ({CLASSIFIED})
    group by city_code
),
census as (
    select area as city_code, area_name, m76 + m77 as census_m76_m77
    from read_csv('{CENSUS}', all_varchar = false, types = {{'area': 'VARCHAR'}})
)
select
    k.city_code,
    c.area_name as city_name,
    k.open,
    k.food_service,
    k.institution,
    k.convenience,
    k.supermarket_deli,
    k.other_category,
    k.unknown_type,
    c.census_m76_m77,
    round(k.food_service / nullif(c.census_m76_m77, 0), 2) as food_service_per_census,
    k.open_with_signal,
    k.food_service_with_signal,
    round((k.food_service - k.food_service_with_signal) / nullif(c.census_m76_m77, 0), 2)
        as food_service_without_signal_per_census,
    round(k.open / nullif(c.census_m76_m77, 0), 2) as open_per_census
from kinds as k
left join census as c using (city_code)
order by k.city_code
"""


def main(path: str) -> None:
    con = duckdb.connect(path, read_only=True)
    con.sql(COVERAGE).show(max_rows=100, max_width=250)
    con.sql(CENSUS_RATIO).show(max_rows=100, max_width=250)
    con.sql(
        f"""
        select kind, count(*) as rows from ({CLASSIFIED}) group by kind order by rows desc
        """
    ).show()


if __name__ == "__main__":
    main(sys.argv[1])
