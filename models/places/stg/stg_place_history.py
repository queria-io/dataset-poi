"""前のビルドまでの店の状態の履歴（places.place_history と同じ形）。公開中の表があればそれを読み、まだ無ければ公開中の
poi の全バージョンを古い順に読んで作る（pipelines/history.py）。環境変数 POI_HISTORY=0 では読まない（0 行）"""

import os

from pipelines import history


def model(dbt, session):
    dbt.config(materialized="table")
    published = session.execute(
        "select count(*) from information_schema.tables"
        " where table_catalog = 'poi' and table_schema = 'places' and table_name = 'place_history'"
    ).fetchone()[0]
    if os.environ.get("POI_HISTORY", "1") == "0":
        session.execute(f"create or replace temp table place_history ({history.COLUMNS})")
    elif published:
        session.execute("create or replace temp table place_history as select * from poi.places.place_history")
    else:
        history.rebuild(session)
    return session.sql("select * from temp.place_history")
