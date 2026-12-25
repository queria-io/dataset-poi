"""統合 POI データパイプライン。

1. dbt: 材料の公開データセット（profiles.yml で ATTACH）を読み、突き合わせと 1 店 1 行の表をビルド
2. quality: docs/quality.md の網羅率の数字を書き直す
"""

import logging
import os
import re
from pathlib import Path
from urllib.request import Request, urlopen

from dbt.cli.main import dbtRunner

from pipelines.quality import update_from_build

logging.basicConfig(level=logging.INFO, format="%(message)s")
logger = logging.getLogger("pipelines")


UPSTREAM = re.compile(r"(https://data\.queria\.io/datasets/queria/\w+/)\{\{ env_var\('(\w+)'")


def published_version(repository):
    """公開中のバージョンのフォルダ (versions/<ID>/)。"""
    request = Request(
        f"{repository}refs/heads/main", headers={"User-Agent": os.environ.get("QUERIA_USER_AGENT") or "queria-build"}
    )
    with urlopen(request, timeout=60) as response:
        return f"versions/{response.read().decode().strip()}/"


def pin_upstream():
    """材料のデータセットの読むバージョンを始めに固定し、途中で公開し直されても同じものを読む。"""
    for url, name in UPSTREAM.findall(Path("profiles.yml").read_text()):
        os.environ[name] = published_version(url)
        logger.info("%s: %s", name, os.environ[name])


def dbt_build():
    pin_upstream()
    dbt = dbtRunner()
    for command in (["deps"], ["build"]):
        result = dbt.invoke(command)
        if not result.success:
            raise SystemExit(f"dbt {' '.join(command)} failed")


def main():
    logger.info("1/2: dbt build")
    dbt_build()

    logger.info("2/2: docs/quality.md の数字")
    update_from_build()


if __name__ == "__main__":
    main()
