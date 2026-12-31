"""店の公的な一覧を取得する。

- ニューヨーク市の飲食店の検査結果（営業中の店だけが載る）
- ニューヨーク州の食料品店の免許
- ロサンゼルス郡の飲食店と食料品店の許可（四半期ごとに新しい URL で公開される）
- サンフランシスコ市の事業者の登録
- シアトル市の事業免許
- 米国農務省の SNAP の取扱店（今の一覧と、2005 年からの履歴）
"""

import json
import zipfile
from itertools import count, takewhile
from pathlib import Path
from urllib.parse import urlencode

from shared.fetch import fetch, fetch_file, write_atomic

USER_AGENT = "queria-dataset-us-poi (+https://github.com/queria-io/dataset-us-poi)"
FOLDER = Path("data/food")

SNAP_LAYER = (
    "https://services1.arcgis.com/RLQu0rK7h4kbsBq5/arcgis/rest/services/snap_retailer_location_data/FeatureServer/0"
)
# 範囲はニューヨーク市・ロサンゼルス郡・サンフランシスコ市・シアトル市（市の外の行は int_establishment で除く）。SNAP の County の列は市の区ではなく郡の名前
SNAP_WHERE = (
    "(State='NY' AND County IN ('NEW YORK','KINGS','QUEENS','BRONX','RICHMOND'))"
    " OR (State='CA' AND County IN ('LOS ANGELES','SAN FRANCISCO'))"
    " OR (State='WA' AND County='KING')"
)

LA_TITLE = "Environmental Health Restaurant and Market Inventory"
LA_ORGANIZATION = "RmCCgQtiZLDCtblq"
# 所有者の住所は取得しない。所有者の名前は、店の名前が個人の氏名かを調べるのに使い、公開しない
LA_FIELDS = (
    "FACILITY_ID,FACILITY_NAME,RECORD_ID,PROGRAM_NAME,PE_DESCRIPTION,"
    "FACILITY_ADDRESS,FACILITY_ZIP,LATITUDE,LONGITUDE,OWNER_NAME"
)

PAGE_SIZE = 1000

# 閉店の届けが無い事業所。どの業種を使うかは stg で決める
SF_WHERE = (
    "location_end_date IS NULL AND dba_end_date IS NULL AND administratively_closed IS NULL AND city = 'San Francisco'"
)

FILES = {
    "nyc_restaurants.csv": (
        "https://data.cityofnewyork.us/resource/43nn-pn8j.csv?"
        + urlencode(
            {
                "$select": "camis,dba,boro,building,street,zipcode,phone,cuisine_description,"
                "inspection_date,record_date,latitude,longitude",
                "$order": ":id",
                "$limit": 2_000_000,
            }
        ),
        "https://data.cityofnewyork.us/Health/DOHMH-New-York-City-Restaurant-Inspection-Results/43nn-pn8j",
    ),
    "ny_food_stores.csv": (
        "https://data.ny.gov/resource/9a8c-vfzj.csv?" + urlencode({"$order": ":id", "$limit": 1_000_000}),
        "https://data.ny.gov/Economic-Development/Retail-Food-Stores/9a8c-vfzj",
    ),
    "sf_businesses.csv": (
        "https://data.sf.gov/resource/g8m3-pdis.csv?"
        + urlencode(
            {
                "$select": "uniqueid,ownership_name,dba_name,full_business_address,business_zip,self_reported_naics_code,"
                "lic_code_descriptions_list,location",
                "$where": SF_WHERE,
                "$order": ":id",
                "$limit": 1_000_000,
            }
        ),
        "https://data.sf.gov/Economy-and-Community/Registered-Business-Locations-San-Francisco/g8m3-pdis",
    ),
    "seattle_businesses.csv": (
        "https://data.seattle.gov/resource/wnbq-64tb.csv?"
        + urlencode(
            {
                "$select": "city_account_number,business_legal_name,trade_name,naics_code,street_address,zip",
                "$where": "city = 'SEATTLE'",
                "$order": ":id",
                "$limit": 1_000_000,
            }
        ),
        "https://data.seattle.gov/City-Administration/Active-Business-License-Tax-Certificate/wnbq-64tb",
    ),
    "snap_history.zip": (
        "https://www.fna.usda.gov/sites/default/files/resource-files/snap-retailer-locator-data2005-2025.zip",
        "https://www.fna.usda.gov/snap/retailer-locator/data",
    ),
}


def download_file(name: str) -> dict:
    url, page = FILES[name]
    return {**fetch_file(url, FOLDER / name, user_agent=USER_AGENT), "file_name": name, "page_url": page}


def extract_history() -> None:
    """ZIP に 1 つだけある CSV を取り出す。"""
    with zipfile.ZipFile(FOLDER / "snap_history.zip") as archive:
        [name] = [name for name in archive.namelist() if name.endswith(".csv")]
        write_atomic(FOLDER / "snap_history.csv", archive.read(name))


def arcgis(url: str, **params) -> dict:
    body = json.loads(fetch(f"{url}?{urlencode({'f': 'json', **params})}", user_agent=USER_AGENT))
    if "error" in body:
        raise RuntimeError(f"{url}: {body['error']}")
    return body


def arcgis_page(layer: str, where: str, fields: str, offset: int) -> list[dict]:
    body = arcgis(
        f"{layer}/query",
        where=where,
        outFields=fields,
        returnGeometry="false",
        orderByFields="ObjectId",
        resultOffset=offset,
        resultRecordCount=PAGE_SIZE,
    )
    return [feature["attributes"] for feature in body["features"]]


def arcgis_rows(layer: str, where: str, fields: str) -> list[dict]:
    """1 回に 1,000 件までなので、空の答えが返るまで読む。"""
    pages = takewhile(len, (arcgis_page(layer, where, fields, offset) for offset in count(0, PAGE_SIZE)))
    rows = [row for page in pages for row in page]
    expected = arcgis(f"{layer}/query", where=where, returnCountOnly="true")["count"]
    if len(rows) != expected or not rows:
        raise RuntimeError(f"{layer}: {len(rows)} 件（配布元の件数は {expected}）")
    return rows


def la_layer() -> str:
    """郡の一覧の最新の URL。更新のたびに URL が変わるので、題名で探す。"""
    found = arcgis(
        "https://www.arcgis.com/sharing/rest/search",
        q=f'title:"{LA_TITLE}" AND orgid:{LA_ORGANIZATION} AND type:"Feature Service"',
        num=100,
    )["results"]
    items = [item for item in found if item["title"].startswith(LA_TITLE)]
    if not items:
        raise RuntimeError(f"{LA_TITLE}: 見つからない")
    return f"{max(items, key=lambda item: item['created'])['url']}/0"


def write_rows(name: str, rows: list[dict]) -> int:
    write_atomic(FOLDER / name, "\n".join(map(json.dumps, rows)).encode())
    return len(rows)


def download_snap() -> int:
    return write_rows("snap_current.ndjson", arcgis_rows(SNAP_LAYER, SNAP_WHERE, "*"))


def download_la() -> int:
    layer = la_layer()
    rows = arcgis_rows(layer, "1=1", LA_FIELDS)
    return write_rows("la_food_facilities.ndjson", [{**row, "layer_url": layer} for row in rows])


def download_food() -> dict[str, int]:
    FOLDER.mkdir(parents=True, exist_ok=True)
    files = [download_file(name) for name in FILES]
    extract_history()
    write_atomic(FOLDER / "source_files.json", json.dumps(files).encode())
    return {"SNAP": download_snap(), "Los Angeles County": download_la()}
