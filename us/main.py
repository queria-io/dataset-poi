"""アメリカの店舗のデータパイプライン。

1. food: 飲食店と食料品店の公的な一覧を取得する
2. dbt: 一覧の表と、地図データなどと照合した 1 行 1 店の表をビルドする
"""

import logging
import os
import re
from pathlib import Path

from dbt.cli.main import dbtRunner

from pipelines.food import download_food
from shared.fetch import fetch

logging.basicConfig(level=logging.INFO, format="%(message)s")
logger = logging.getLogger("pipelines")

UPSTREAM = re.compile(r"(https://data\.queria\.io/datasets/queria/\w+/)\{\{ env_var\('(\w+)'")


def pin_upstream():
    """材料のデータセットの読むバージョンを始めに固定し、途中で公開し直されても同じものを読む。"""
    for url, name in UPSTREAM.findall(Path("profiles.yml").read_text()):
        version = fetch(f"{url}refs/heads/main", user_agent=os.environ.get("QUERIA_USER_AGENT") or "queria-build")
        os.environ[name] = f"versions/{version.decode().strip()}/"
        logger.info("%s: %s", name, os.environ[name])


def dbt_build():
    pin_upstream()
    dbt = dbtRunner()
    for command in (["deps"], ["build"]):
        result = dbt.invoke(command)
        if not result.success:
            raise SystemExit(f"dbt {' '.join(command)} failed")


def main():
    logger.info("1/2: food (飲食店と食料品店の一覧)")
    for name, rows in download_food().items():
        logger.info("  %s: %d rows", name, rows)

    logger.info("2/2: dbt build")
    dbt_build()


if __name__ == "__main__":
    main()
