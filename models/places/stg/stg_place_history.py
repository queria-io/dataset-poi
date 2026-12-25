"""前のビルドまでの店の状態の履歴（places.place_history と同じ形）。公開中の表があればそれを読み、まだ無ければ公開中の
poi の全バージョンを古い順に読んで作る（pipelines/history.py）。環境変数 POI_HISTORY=0 では読まない（0 行）"""

import os

from pipelines import history

# stg_registry.sql の operator_named・organization_pattern・肩書と同じ決まり
OPERATOR_NAMED = " or ".join(
    f"starts_with(source, '{prefix}')"
    for prefix in (
        "鹿児島県 鹿児島県食品営業許可",
        "鹿児島市 食品営業許可全施設一覧",
        "豊田市 食品営業許可",
        "福島市食品営業許可",
        "高崎市食品営業許可",
    )
)
ORGANIZATION = r"株式会社|有限会社|合同会社|合資会社|合名会社|法人|組合|公社|協会|連合会|㈱|㈲|（株）|\(株\)|（有）|\(有\)"
TITLE = r"（代）|\(代\)|㈹|代表|理事長|組合長|会長|社長|取締役"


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
    # 名称の欄に営業者が入っている台帳（stg_registry が読まない行）から来た過去の状態を落とす。個人の氏名を履歴に残さない
    session.execute(
        f"""
        delete from temp.place_history as h
        where (left(h.city_code, 2) in ('07', '46') or h.city_code in ('10202', '23211'))
          and h.name in (
              select name from japan_facilities.food.permit
              where ({OPERATOR_NAMED})
                and (not regexp_matches(name, '{ORGANIZATION}') or regexp_matches(name, '{TITLE}'))
          )
        """
    )
    return session.sql("select * from temp.place_history")
