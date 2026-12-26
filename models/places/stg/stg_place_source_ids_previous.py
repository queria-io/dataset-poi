"""公開中（前のビルド）の places.place_source_ids。範囲の都道府県の店の行だけを読む。まだ公開されていないときと、
環境変数 POI_HISTORY=0 のときは 0 行"""

import os

from pipelines import history

COLUMNS = "poi_id varchar, source varchar, source_id varchar, is_merged_duplicate boolean"


def model(dbt, session):
    dbt.config(materialized="table")
    if os.environ.get("POI_HISTORY", "1") == "0" or not history.is_published(session, "place_source_ids"):
        session.execute(f"create or replace temp table previous_source_ids ({COLUMNS})")
        return session.sql("select * from temp.previous_source_ids")
    codes = ", ".join(f"'{c}'" for c in history.prefectures())
    return session.sql(
        f"""
        select poi_id, source, source_id, is_merged_duplicate
        from poi.places.place_source_ids
        where poi_id in (select poi_id from poi.places.places where left(city_code, 2) in ({codes}))
        """
    )
