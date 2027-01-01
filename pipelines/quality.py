"""公開する places.places の店の数を経済センサスの事業所数と比べ、docs/quality.md の数字を書き直す。

main.py が dbt build の後に呼ぶ。店の数はビルドした places を dbt show で数え、経済センサスは Queria で
公開している e_stat.economic_census を読む。数字は docs/quality.md の <!-- quality:<名前> --> と
<!-- /quality:<名前> --> の間だけを書き換え、ほかの文は手で書いたまま残す。

    uv run python -m pipelines.quality --published   # 公開中の queria/poi で数え直す（ビルドなし）

店の数は行数でなく、count_weight の合計で数える。
比べる業種は日本標準産業分類（平成 25 年改定）の中分類で、店の側は industry_detail_code の上 2 桁。
経済センサスは区市町村・都道府県別に大分類（M・N・P）と小売業の中分類（56〜60）しか無いので、その粒度で比べる。
"""

import argparse
import logging
import re
from collections.abc import Callable, Iterable
from pathlib import Path

logger = logging.getLogger("pipelines")

DOCUMENT = Path("docs/quality.md")

# (見出し, 店の industry_detail_code の上 2 桁, 経済センサスの表, その表の industry_code)。
# 細分類を付けていない中分類（各種商品・衣服・機械器具の小売など）は比べない
GROUPS = (
    ("宿泊・飲食", ("75", "76", "77"), "establishment_industry", "M"),
    ("医療・福祉", ("83", "84", "85"), "establishment_industry", "P"),
    ("洗濯・理美容・娯楽", ("78", "79", "80"), "establishment_industry", "N"),
    ("飲食料品小売", ("58",), "retail_municipality", "58"),
    ("その他の小売", ("60",), "retail_municipality", "60"),
    ("教育・学習支援", ("81", "82"), "establishment_industry", "O"),
)

BASIS = (
    ("public_facility_list", "公的な施設一覧"),
    ("registry", "台帳"),
    ("official_store_list", "公式の店舗一覧"),
    ("map_data", "地図データだけ"),
)

Rows = list[tuple]
Run = Callable[[str], Rows]


def group_case() -> str:
    # 飲食店（operating_probability のある店）は、細分類が無くても数える
    whens = " ".join(
        f"when left(industry_detail_code, 2) in ({', '.join(repr(c) for c in codes)}) then {name!r}"
        for name, codes, _, _ in GROUPS
    )
    return f"case when operating_probability is not null then {GROUPS[0][0]!r} {whens} end"


def place_counts(run: Run, place: str) -> Rows:
    # (都道府県コード 2 桁, 業種のまとまり, 店の数, 地図データだけの店を除いた数)
    return run(f"""
        select left(city_code, 2) as pref, {group_case()} as grp,
            round(sum(count_weight))::bigint,
            round(coalesce(sum(count_weight) filter (where publish_basis <> 'map_data'), 0))::bigint
        from {place}
        where status <> 'closed'
        group by 1, 2
        having grp is not null
    """)


def basis_counts(run: Run, place: str) -> Rows:
    return run(f"""
        select publish_basis, count(*), count(*) filter (where existence_source_count >= 2)
        from {place} group by all
    """)


def census_counts(run: Run) -> Rows:
    # (都道府県コード 2 桁（全国は 00）, 都道府県名, 表, industry_code, 事業所数)
    return run("""
        select left(area_code, 2), area_name, 'establishment_industry', industry_code, establishments
        from e_stat.economic_census.establishments_by_industry_and_city
        where organization_code = '0' and area_level in ('national', 'prefecture') and industry_code in ('M', 'N', 'O', 'P')
        union all
        select left(area_code, 2), area_name, 'retail_municipality', industry_code, establishments
        from e_stat.economic_census.retail_establishments_by_city
        where area_level in ('national', 'prefecture') and industry_level = 2
    """)


def ratio(numerator: int, denominator: int | None) -> str:
    return f"{numerator / denominator:.0%}" if denominator else "-"


def national_table(places: Rows, census: Rows) -> str:
    totals = {}
    for _, grp, n, verified in places:
        all_, ver = totals.get(grp, (0, 0))
        totals[grp] = (all_ + n, ver + verified)
    census_national = {(table, code): e for pref, _, table, code, e in census if pref == "00"}
    lines = [
        "| 業種（産業分類） | 経済センサスの事業所数 | 店の数 | 比 | 地図データだけを除く | 比 |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for name, codes, table, code in GROUPS:
        denominator = census_national.get((table, code))
        n, verified = totals.get(name, (0, 0))
        lines.append(
            f"| {name}（{'・'.join(codes)}） | {denominator or 0:,} | {n:,} | {ratio(n, denominator)} "
            f"| {verified:,} | {ratio(verified, denominator)} |"
        )
    return "\n".join(lines)


def prefecture_table(places: Rows, census: Rows) -> str:
    counts = {(pref, grp): (n, verified) for pref, grp, n, verified in places}
    names = {pref: name for pref, name, *_ in census if pref != "00"}
    denominators = {(pref, table, code): e for pref, _, table, code, e in census}
    shown = GROUPS[:5]
    header = " | ".join(name for name, *_ in shown)
    lines = [f"| 都道府県 | {header} |", "| --- |" + " ---: |" * len(shown)]
    for pref in sorted(names):
        cells = []
        for name, _, table, code in shown:
            n, verified = counts.get((pref, name), (0, 0))
            denominator = denominators.get((pref, table, code))
            cells.append(f"{ratio(n, denominator)}（{ratio(verified, denominator)}）")
        lines.append(f"| {names[pref]} | {' | '.join(cells)} |")
    return "\n".join(lines)


def basis_table(rows: Rows) -> str:
    counts = {basis: (n, multi) for basis, n, multi in rows}
    total = sum(n for n, _ in counts.values())
    lines = [
        "| 根拠（publish_basis） | 店の数 | 割合 | うち出典が 2 つ以上 |",
        "| --- | ---: | ---: | ---: |",
    ]
    for basis, label in BASIS:
        n, multi = counts.get(basis, (0, 0))
        lines.append(f"| {label}（{basis}） | {n:,} | {ratio(n, total)} | {multi:,} |")
    lines.append(f"| 計 | {total:,} | | |")
    return "\n".join(lines)


def replace_sections(text: str, sections: dict[str, str]) -> str:
    for name, body in sections.items():
        pattern = re.compile(rf"(<!-- quality:{name} -->\n)(?:.*?\n)?(<!-- /quality:{name} -->)", re.DOTALL)
        if not pattern.search(text):
            raise RuntimeError(f"{DOCUMENT} has no quality:{name} section")
        text = pattern.sub(lambda m, body=body: m.group(1) + body + "\n" + m.group(2), text)
    return text


def write_document(run_place: Run, place: str, run_census: Run) -> None:
    places = place_counts(run_place, place)
    census = census_counts(run_census)
    sections = {
        "basis": basis_table(basis_counts(run_place, place)),
        "national": national_table(places, census),
        "prefecture": prefecture_table(places, census),
    }
    DOCUMENT.write_text(replace_sections(DOCUMENT.read_text(), sections))
    logger.info("quality: wrote %s", DOCUMENT)


def queria_runner() -> Run:
    import duckdb
    from shared.scripts.project_catalog import catalogs

    conn = duckdb.connect()
    conn.execute("LOAD ducklake; LOAD httpfs")
    attached = set()

    def run(sql):
        for name in ("e_stat", "poi"):
            if name not in attached and f"{name}." in sql:
                url, data = next(catalogs(name))
                conn.execute(f"ATTACH 'ducklake:{url}' AS {name} (DATA_PATH '{data}', OVERRIDE_DATA_PATH true, READ_ONLY)")
                attached.add(name)
        return conn.sql(sql).fetchall()

    return run


def dbt_runner() -> Run:
    from dbt.cli.main import dbtRunner

    dbt = dbtRunner()

    def run(sql: str) -> Rows:
        result = dbt.invoke(["show", "--inline", sql, "--limit", "-1", "--quiet"])
        if not result.success:
            raise RuntimeError(f"dbt show failed: {result.exception}")
        return [tuple(row) for row in result.result.results[0].agate_table.rows]

    return run


def update_from_build() -> None:
    # 文書の数字のために、ビルドしたデータの公開を止めない。直せなかったときは前の数字のまま残す
    try:
        write_document(dbt_runner(), "{{ ref('places') }}", queria_runner())
    # 取得元の不調・dbt の失敗のどちらでも、データの公開は続ける
    except Exception:
        logger.exception("quality: could not update %s; keeping the previous numbers", DOCUMENT)


def main(argv: Iterable[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--published", action="store_true", help="公開中の queria/poi で数える")
    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    if args.published:
        run = queria_runner()
        write_document(run, "poi.places.places", run)
    else:
        update_from_build()


if __name__ == "__main__":
    main()
