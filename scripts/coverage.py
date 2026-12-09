"""手元でビルドした places.places を区市町村ごとに数え、経済センサスの事業所数と比べる。

    PYTHONPATH=. uv run python scripts/coverage.py <ビルドした DuckDB のファイル> [--cities 13212 ...]

1 つ目の表: 公開の places の状態ごとの件数（confirmed / registry_only / closed / official_store）と台帳の網羅率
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

--cities を付けると、その区市町村について全業種の表も出す。
- 利用者向けの分類（category_group）ごとの、公開の places と非公開の unverified_places の件数と、根拠の種類ごとの件数
- 経済センサスの民営事業所数との比。営業中とみなす行（is_open が真）だけのものと、map_only と unverified_places を足したものを並べる。
  中分類ごとと、category_group に近いまとまりごと（CENSUS_GROUP）に出す。
  分母は令和 3 年経済センサス‐活動調査（産業横断的集計 東京都概況）第 20 表「区市町村、産業中分類別民営事業所数」
  （東京都総務局）。reference/census/economic_census_2021_private_by_industry.csv に東京都の区市町村の行を置いた。
  民営だけなので、公務（98）・郵便局の一部などは分母に入らない
- excluded_places の除外の理由ごとの件数
- 開業日（opened_date）を持つ行の数と、根拠ごとの件数

ビルドの一部ではない。公開するものは何も書かない。
"""

import argparse

import duckdb

CENSUS = "reference/census/economic_census_2021_accommodation_food.csv"
CENSUS_BY_INDUSTRY = "reference/census/economic_census_2021_private_by_industry.csv"

COVERAGE = """
with counts as (
    select
        p.city_code,
        any_value(r.city_name) as city_name,
        count(*) filter (where status = 'confirmed') as confirmed,
        count(*) filter (where status = 'registry_only') as registry_only,
        count(*) filter (where status = 'closed') as closed,
        count(*) filter (where status = 'official_store') as official_store
    from places.places as p
    left join (select distinct city_code, city_name from places.int_registry_establishment) as r using (city_code)
    group by all
)
select
    city_code,
    city_name,
    confirmed,
    registry_only,
    closed,
    official_store,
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
        when p.overture_industry_code is not null and p.overture_industry_code not in ('76', '77') then 'other_category'
        when p.overture_id is null and p.business_types is null then 'unknown_type'
        else 'food_service'
    end as kind
from places.places as p
where p.is_open
  -- 飲食店営業の許可のある店と、業種の無い台帳（渋谷区）の店だけを見る（理美容・食料品の販売だけの店は除く）
  and (p.business_types is null or p.business_types like '%飲食店営業%' or p.business_types like '%喫茶店営業%')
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


# 経済センサスの中分類を、places の category_group に近いまとまりに寄せる。センサスの側は Overture の基本カテゴリや
# 台帳の業種で分けられないので、78（理美容とクリーニング）と、59・60・89（自動車）は分けずに数える。
# places の側も同じまとまりで、行の industry_code から数える（category_group では数えない）
CENSUS_GROUP = """
case
    when industry_code in ('76', '77') then '飲食'
    when industry_code = '58' then '食料品小売'
    when industry_code in ('56', '57', '59', '60', '61', '89') then 'その他小売・自動車'
    when industry_code = '78' then '理美容・クリーニング'
    when industry_code = '75' then '宿泊'
    when industry_code in ('83', '84') then '医療'
    when industry_code = '85' then '介護福祉・保育'
    when industry_code in ('81', '82') then '教育'
    when industry_code = '80' then '娯楽'
    when industry_code in ('62', '63', '64', '65', '66', '67') then '金融'
    when industry_code in ('68', '69', '72', '74', '79', '95') then '生活サービス'
    when industry_code in ('86', '97', '98') then '公共'
    when industry_code is null then '(産業分類なし)'
    else 'その他'
end
"""


def city_tables(con: duckdb.DuckDBPyConnection, cities: list[str]) -> None:
    con.execute("create temp table city as select unnest($1::varchar[]) as city_code", [cities])
    con.execute(
        """
        create temp table rows as
        select *, true as is_public from places.places where city_code in (select city_code from city)
        union all by name
        select *, false as is_public from places.unverified_places where city_code in (select city_code from city)
        """
    )

    print("分類ごとの公開（places）と非公開（unverified_places）の件数。public_open は営業中とみなす行（is_open が真）")
    con.sql(
        """
        select
            coalesce(category_group, '(なし)') as category_group,
            count(*) filter (where is_public and is_open) as public_open,
            count(*) filter (where status = 'confirmed') as confirmed,
            count(*) filter (where status = 'registry_only') as registry_only,
            count(*) filter (where status = 'official_store') as official_store,
            count(*) filter (where status = 'map_only') as map_only,
            count(*) filter (where publish_basis = 'registry') as basis_registry,
            count(*) filter (where publish_basis = 'public_facility_list') as basis_public_list,
            count(*) filter (where publish_basis = 'official_store_list') as basis_official_store,
            count(*) filter (where publish_basis = 'map_data') as basis_map_data,
            count(*) filter (where status = 'closed') as closed,
            count(*) filter (where not is_public) as unverified,
            count(*) filter (where status = 'map_only' and website_status = 'ok') as map_only_website_ok,
            count(*) filter (where status = 'map_only' and overture_confidence >= 0.9) as map_only_conf_090
        from rows
        group by all
        order by public_open desc
        """
    ).show(max_rows=100, max_width=300)

    print("経済センサス（民営事業所数）との比。public は営業中とみなす行（is_open が真）、all は map_only と非公開の行を足したもの")
    con.sql(
        f"""
        with counted as (
            select {CENSUS_GROUP} as census_group,
                count(*) filter (where is_public and is_open) as public_open,
                count(*) filter (where status <> 'closed') as with_unverified
            from rows
            group by all
        ),
        census as (
            select {CENSUS_GROUP} as census_group, sum(establishments) as census
            from read_csv('{CENSUS_BY_INDUSTRY}', types = {{'area': 'VARCHAR', 'industry_code': 'VARCHAR'}})
            where area in (select city_code from city) and industry_code is not null
            group by all
        )
        select census_group, public_open, with_unverified, census,
            round(public_open / nullif(census, 0), 2) as public_per_census,
            round(with_unverified / nullif(census, 0), 2) as all_per_census
        from counted
        full join census using (census_group)
        order by census desc nulls last
        """
    ).show(max_rows=100, max_width=250)

    print("中分類ごとの比（営業中とみなす行と、map_only と非公開の行を足した行）")
    con.sql(
        f"""
        with counted as (
            select industry_code,
                count(*) filter (where is_public and is_open) as public_open,
                count(*) filter (where status <> 'closed') as with_unverified
            from rows
            group by all
        ),
        census as (
            select industry_code, any_value(industry_major_code) as major, any_value(industry_name) as industry_name,
                sum(establishments) as census
            from read_csv('{CENSUS_BY_INDUSTRY}', types = {{'area': 'VARCHAR', 'industry_code': 'VARCHAR'}})
            where area in (select city_code from city) and industry_code is not null
            group by all
        )
        select industry_code, c.major, c.industry_name, coalesce(public_open, 0) as public_open,
            coalesce(with_unverified, 0) as with_unverified, c.census,
            round(public_open / nullif(c.census, 0), 2) as public_per_census,
            round(with_unverified / nullif(c.census, 0), 2) as all_per_census
        from counted
        full join census as c using (industry_code)
        where coalesce(with_unverified, 0) > 0 or c.census > 0
        order by industry_code nulls last
        """
    ).show(max_rows=100, max_width=250)

    print("除外の理由（excluded_places）")
    con.sql(
        """
        select exclude_reason, count(*) as rows,
            count(*) filter (where overture_exclude_reason is not null) as from_overture_exclude_reason
        from places.excluded_places
        where city_code in (select city_code from city)
        group by all order by rows desc
        """
    ).show()

    print("分類の決まらない行（category_group が NULL）と、除外した no_industry の行")
    con.sql(
        """
        select 'place' as source, count(*) as rows from rows where is_public and category_group is null
        union all
        select 'unverified_places', count(*) from rows where not is_public and category_group is null
        union all
        select 'excluded_places (no_industry)', count(*) from places.excluded_places
        where city_code in (select city_code from city) and exclude_reason = 'no_industry'
        """
    ).show()

    print("開業日（opened_date）")
    con.sql(
        """
        select status, opened_date_basis, count(*) as rows, min(opened_date) as first, max(opened_date) as last,
            count(*) filter (where opened_date >= current_date - interval 1 year) as within_1_year
        from rows
        where opened_date is not null
        group by all order by all
        """
    ).show()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("database")
    parser.add_argument("--cities", nargs="*", default=[])
    args = parser.parse_args()
    con = duckdb.connect(args.database, read_only=True)
    con.sql(COVERAGE).show(max_rows=100, max_width=250)
    con.sql(CENSUS_RATIO).show(max_rows=100, max_width=250)
    con.sql(
        f"""
        select kind, count(*) as rows from ({CLASSIFIED}) group by kind order by rows desc
        """
    ).show()
    if args.cities:
        city_tables(con, args.cities)


if __name__ == "__main__":
    main()
