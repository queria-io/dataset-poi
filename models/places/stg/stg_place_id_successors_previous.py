"""公開中（前のビルド）の places.place_id_successors。まだ公開されていないときと、環境変数 POI_HISTORY=0 のときは 0 行"""

import os

from pipelines import history

COLUMNS = "previous_poi_id varchar, poi_id varchar, sources varchar[], is_unique boolean, changed_at timestamptz"


def model(dbt, session):
    dbt.config(materialized="table")
    if os.environ.get("POI_HISTORY", "1") == "0" or not history.is_published(session, "place_id_successors"):
        session.execute(f"create or replace temp table previous_successors ({COLUMNS})")
        return session.sql("select * from temp.previous_successors")
    return session.sql("select * from poi.places.place_id_successors")
