"""Overture Maps の過去のリリースから、範囲の都道府県の places の ID を取る。

閉店の手がかりに使う。前のリリースにあって最新のリリースから消えた点は、閉店か統合のことが多い。
Overture は配布元に直近 2 か月ほどのリリースしか残さないので、取れるのはバケットに残っているものだけ。
同じ日の再リリース（.N）は最後のものだけを取る。最新のリリースは overturemaps.places.place にあるので取らない。

出力: data/history/overture_<release>_<都道府県コード>.parquet（id・名称・位置・リリース）。一度取ったリリースと範囲の組は取り直さない。
"""

import logging
import re
from pathlib import Path
from urllib.request import Request, urlopen
from xml.etree import ElementTree

import duckdb

logger = logging.getLogger("pipelines")

USER_AGENT = "dataset-poi (+https://github.com/queria-io/dataset-poi)"
BUCKET = "overturemaps-us-west-2"
REGION = "us-west-2"
LIST_URL = f"https://{BUCKET}.s3.{REGION}.amazonaws.com/?list-type=2&prefix=release/&delimiter=/"
RELEASE_PATTERN = re.compile(r"^release/(\d{4}-\d{2}-\d{2})\.(\d+)/$")

OUTPUT_DIR = Path("data/history")


def releases() -> list[str]:
    request = Request(LIST_URL, headers={"User-Agent": USER_AGENT})
    with urlopen(request, timeout=60) as response:
        root = ElementTree.fromstring(response.read())
    namespace = {"s3": root.tag.split("}")[0].strip("{")}
    latest_per_day: dict[str, int] = {}
    for prefix in root.iterfind("s3:CommonPrefixes/s3:Prefix", namespace):
        if match := RELEASE_PATTERN.match(prefix.text or ""):
            day, n = match.group(1), int(match.group(2))
            latest_per_day[day] = max(n, latest_per_day.get(day, n))
    return [f"{day}.{n}" for day, n in sorted(latest_per_day.items())]


def bbox_condition(bboxes: list[tuple[float, float, float, float]], x: str, y: str) -> str:
    """外接矩形（xmin, ymin, xmax, ymax）のどれかに入る条件。行グループの統計で読み飛ばすのに使う"""
    return (
        "("
        + " or ".join(
            f"({x} between {xmin} and {xmax} and {y} between {ymin} and {ymax})" for xmin, ymin, xmax, ymax in bboxes
        )
        + ")"
    )


def download_overture_history(
    current_release: str, area: Path, bboxes: dict[str, tuple[float, float, float, float]]
) -> list[Path]:
    """current_release より前のリリースを取る。area は範囲の区市町村の区域（geometry 列）の parquet、
    bboxes は都道府県コードごとの外接矩形（xmin, ymin, xmax, ymax）。外接矩形は区域で絞る前に、行グループの統計で
    読み飛ばすのに使う。ファイル名に範囲の都道府県コードを入れるので、範囲を変えると取り直す"""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect()
    for extension in ("httpfs", "spatial"):
        con.install_extension(extension)
        con.load_extension(extension)
    con.execute("set enable_progress_bar = false")
    con.execute(f"SET s3_region = '{REGION}'")
    con.execute(f"CREATE SECRET overture (TYPE s3, PROVIDER config, REGION '{REGION}')")
    con.execute(f"create table area as select geometry from '{area}'")
    # 全国の範囲では都道府県コードを並べると長くなるので all と書く
    scope = "all" if len(bboxes) == 47 else "-".join(sorted(bboxes))
    in_bbox = bbox_condition(list(bboxes.values()), "p.bbox.xmin", "p.bbox.ymin")
    paths = []
    for release in releases():
        if release >= current_release:
            continue
        output = OUTPUT_DIR / f"overture_{release}_{scope}.parquet"
        paths.append(output)
        if output.exists():
            continue
        # 途中で止まると壊れたファイルが残り、次の実行がそれを使うので、一時ファイルに書いてから名前を変える
        partial = output.with_suffix(".parquet.partial")
        source = f"s3://{BUCKET}/release/{release}/theme=places/type=place/*.parquet"
        con.execute(
            f"""
            copy (
                select
                    p.id,
                    p.names.primary as name,
                    p.basic_category,
                    st_y(p.geometry) as latitude,
                    st_x(p.geometry) as longitude,
                    '{release}' as release
                from read_parquet('{source}', hive_partitioning = false) as p
                -- 区域とは結合で照合する（区域どうしは重ならない）。exists にすると点ごとに全区域と比較する
                join area on st_contains(area.geometry, p.geometry)
                where {in_bbox}
                  and p.addresses[1].country = 'JP'
            ) to '{partial}' (format parquet, compression zstd)
            """
        )
        partial.replace(output)
        rows = con.execute(f"select count(*) from '{output}'").fetchone()[0]
        logger.info("overture %s: %d rows in the area", release, rows)
    return paths
