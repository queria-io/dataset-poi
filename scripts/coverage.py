"""手元でビルドした places.place を区市町村ごとに数え、経済センサスの事業所数と比べる。

    PYTHONPATH=. uv run python scripts/coverage.py <ビルドした DuckDB のファイル>

- 状態ごとの件数（confirmed / registry_only / closed / unverified）
- 台帳の網羅率: 有効な許可のある店のうち、Overture と対応が付いた（confirmed）割合
- 経済センサスとの比: 営業中とみなした店（confirmed + registry_only）を、令和 3 年経済センサスの
  宿泊業・飲食サービス業（e_stat.economic_census.stg_economic_census_industry の tab = 102-2021、
  cat02 = 0、cat01 = M）の事業所数で割ったもの。unverified を足した比も出す

ビルドの一部ではない。公開するものは何も書かない。
"""

import sys

import duckdb

from pipelines.sources import connect

CENSUS = """
select area as city_code, value::bigint as census_establishments
from e_stat.economic_census.stg_economic_census_industry
where tab = '102-2021' and cat02 = '0' and cat01 = 'M' and area like '13%'
"""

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
    c.city_code,
    c.city_name,
    c.confirmed,
    c.registry_only,
    c.closed,
    c.unverified,
    round(100.0 * c.confirmed / nullif(c.confirmed + c.registry_only, 0), 1) as matched_pct,
    s.census_establishments,
    round((c.confirmed + c.registry_only) / nullif(s.census_establishments, 0), 2) as open_per_census,
    round((c.confirmed + c.registry_only + c.unverified) / nullif(s.census_establishments, 0), 2)
        as with_unverified_per_census
from counts as c
left join census as s using (city_code)
order by c.city_code
"""


def main(path: str) -> None:
    with connect() as conn:
        census = conn.sql(CENSUS).fetchall()
    con = duckdb.connect(path, read_only=True)
    con.execute("create temp table census (city_code varchar, census_establishments bigint)")
    con.executemany("insert into census values (?, ?)", census)
    con.sql(COVERAGE).show(max_rows=100, max_width=200)
    con.sql(
        """
        select
            count(*) filter (where status = 'confirmed') as confirmed,
            count(*) filter (where status = 'registry_only') as registry_only,
            count(*) filter (where status = 'closed') as closed,
            count(*) filter (where status = 'unverified') as unverified
        from places.place
        """
    ).show()


if __name__ == "__main__":
    main(sys.argv[1])
