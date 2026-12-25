"""店の状態の履歴。前のビルドまでの履歴（stg_place_history）に、今回の places の状態を足す（pipelines/history.py）"""

from pipelines import history


def model(dbt, session):
    dbt.config(materialized="table")
    previous = dbt.ref("stg_place_history")  # noqa: F841 （SQL から名前で読む）
    places = dbt.ref("places")  # noqa: F841
    built_at = dbt.ref("int_build_time").fetchall()[0][0]
    current = session.sql(history.current_sql("places"))  # noqa: F841
    at = f"timestamptz '{built_at.isoformat()}'"
    return session.sql(
        f"select * from ({history.step_sql('previous', 'current', at, history.prefectures())}) order by poi_id, valid_from"
    )
