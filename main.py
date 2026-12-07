"""統合 POI データパイプライン。

1. dbt: 材料の公開データセット（profiles.yml で ATTACH）を読み、突き合わせと 1 店 1 行の表をビルド
2. quality: docs/quality.md の網羅率の数字を書き直す
"""

import logging

from dbt.cli.main import dbtRunner

from pipelines.quality import update_from_build

logging.basicConfig(level=logging.INFO, format="%(message)s")
logger = logging.getLogger("pipelines")


def dbt_build():
    dbt = dbtRunner()
    for command in (["deps"], ["build"], ["docs", "generate"]):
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
