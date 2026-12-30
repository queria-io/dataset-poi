"""飲食店と食料品店の公的な一覧を取得する。

- ニューヨーク市の飲食店の検査結果（営業中の店だけが載る）
- ニューヨーク州の食料品店の免許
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
SNAP_PAGE_SIZE = 1000
# 範囲はニューヨーク市。SNAP の County の列は市の区ではなく郡の名前
SNAP_WHERE = "State='NY' AND County IN ('NEW YORK','KINGS','QUEENS','BRONX','RICHMOND')"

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


def snap_query(**params) -> dict:
    query = urlencode({"where": SNAP_WHERE, "f": "json", **params})
    body = json.loads(fetch(f"{SNAP_LAYER}/query?{query}", user_agent=USER_AGENT))
    if "error" in body:
        raise RuntimeError(f"SNAP: {body['error']}")
    return body


def snap_page(offset: int) -> list[dict]:
    body = snap_query(
        outFields="*",
        returnGeometry="false",
        orderByFields="ObjectId",
        resultOffset=offset,
        resultRecordCount=SNAP_PAGE_SIZE,
    )
    return [feature["attributes"] for feature in body["features"]]


def download_snap() -> int:
    """今の一覧。1 回に 1,000 件までなので、空の答えが返るまで読む。"""
    pages = takewhile(len, map(snap_page, count(0, SNAP_PAGE_SIZE)))
    rows = [row for page in pages for row in page]
    expected = snap_query(returnCountOnly="true")["count"]
    if len(rows) != expected or not rows:
        raise RuntimeError(f"SNAP: {len(rows)} 件（配布元の件数は {expected}）")
    write_atomic(FOLDER / "snap_current.ndjson", "\n".join(map(json.dumps, rows)).encode())
    return len(rows)


def download_food() -> int:
    FOLDER.mkdir(parents=True, exist_ok=True)
    files = [download_file(name) for name in FILES]
    extract_history()
    write_atomic(FOLDER / "source_files.json", json.dumps(files).encode())
    return download_snap()
