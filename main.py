"""統合 POI データパイプライン。

1. sources: 台帳・Overture・AllThePlaces を Queria から読み、正規化した列を足す
2. dbt: 突き合わせと 1 店 1 行の表をビルド
3. quality: docs/quality.md の網羅率の数字を書き直す
"""

import logging

from dbt.cli.main import dbtRunner

from pipelines.quality import update_from_build
from pipelines.sources import download_sources

logging.basicConfig(level=logging.INFO, format="%(message)s")
logger = logging.getLogger("pipelines")


def dbt_build():
    dbt = dbtRunner()
    for command in (["deps"], ["build"], ["docs", "generate"]):
        result = dbt.invoke(command)
        if not result.success:
            raise SystemExit(f"dbt {' '.join(command)} failed")


def main():
    logger.info("1/3: sources (台帳・Overture・AllThePlaces)")
    download_sources()

    logger.info("2/3: dbt build")
    dbt_build()

    logger.info("3/3: docs/quality.md の数字")
    update_from_build()


if __name__ == "__main__":
    main()
