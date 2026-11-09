"""店の座標の近くの Mapillary の画像を探し、画像を読めるモデルに営業の有無を判定させる試行。

    PYTHONPATH=. uv run python scripts/mapillary_trial.py <ビルドした DuckDB のファイル> --city 13212 --per-table 25 \
        --max-yen 500 --csv <人が確かめる CSV の出力先>

- 対象: 指定した区市町村の places.place（confirmed・official_store）と places.place_unverified（unverified）から、
  Overture の座標を持つ店をそれぞれ --per-table 件。category_group ごとに順に 1 件ずつ取り、業種をばらす
- 画像: Mapillary Graph API v4 の images 検索。店から 30m 以内で、カメラの向きが店の方向から ±60 度以内の画像を、
  撮影日の新しい順に最大 3 枚。2024 年以降の画像が無ければ「画像なし」。撮影年の分布を見るため、検索は撮影日で絞らない
- 判定: Cloudflare Workers AI（cf ai run、アカウントは CLOUDFLARE_ACCOUNT_ID）に画像と店名・業種を渡し、
  sign_match / other_store / closed / unknown と理由を JSON で返させる。Workers AI は外の URL を読まないので、
  画像はメモリに読んで data URL にし、本文は名前付きパイプで渡す（ファイルに書かない）
- 画像はファイルに保存しない。記録するのは image_id・captured_at・判定・理由だけ（reference/places/mapillary_trial.jsonl）
- Mapillary のトークンは 1Password（op read）から読み、出力に出さない

ビルドの一部ではない。公開するものは何も書かない。
"""

import argparse
import base64
import csv
import json
import math
import os
import subprocess
import sys
import tempfile
import threading
import time
from datetime import UTC, datetime
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen

import duckdb

MODEL = os.environ.get("POI_VLM_MODEL", "@cf/qwen/qwen3.8-27b")
TOKEN_REF = "op://Development/mapillary/credential"
OUTPUT = Path("reference/places/mapillary_trial.jsonl")
RADIUS_M = 30
ANGLE_DEG = 60
MAX_IMAGES = 3
SINCE = datetime(2024, 1, 1, tzinfo=UTC)
# 1M トークンあたりの USD（cf ai models list の価格）
USD_PER_M_INPUT = 0.45
USD_PER_M_OUTPUT = 3.2
USD_JPY = 150

SYSTEM = """\
あなたは店舗の営業の有無を街路の写真から判定する。地図上の店の位置の近くで、店の方を向いて撮った写真を最大 3 枚と、
店名・業種を渡す。写真は撮影日の新しい順に並んでいる。写真に写っている看板・店構えから、次のどれかを選ぶ。
- sign_match: 店名と一致する看板（表記の違い・英語表記・ロゴを含む）が写っていて、営業しているように見える
- other_store: 店の位置に別の店の看板が写っている
- closed: シャッターが下りたまま・空き店舗・テナント募集・取り壊しなど、営業していないように見える
- unknown: 店の位置が写っていない、看板が読めない、写真から決められない
看板が見えないのに推測で sign_match や closed を選ばない。決められなければ unknown にする。
JSON だけを返す: {"judgment": "sign_match" | "other_store" | "closed" | "unknown", "image_id": 根拠にした写真の番号（1〜3）または null, "reason": "日本語で 1 文"}"""


def mapillary_token() -> str:
    result = subprocess.run(["op", "read", TOKEN_REF], capture_output=True, text=True, timeout=60)
    if result.returncode != 0:
        raise RuntimeError("1Password からトークンを読めなかった")
    return result.stdout.strip()


def load_stores(path: str, city: str, per_table: int) -> list[dict]:
    con = duckdb.connect(path, read_only=True)
    rows = con.execute(
        """
        with candidate as (
            select 'public' as table_name, * from places.place
            where city_code = $city and status in ('confirmed', 'official_store')
            union all by name
            select 'unverified' as table_name, * from places.place_unverified where city_code = $city and status = 'unverified'
        ),
        ranked as (
            select
                table_name, poi_id, status, name, overture_name, category_group, basic_category,
                latitude, longitude,
                row_number() over (partition by table_name, category_group order by md5(poi_id)) as rank_in_group
            from candidate
            where location_source = 'overture' and category_group is not null
        )
        select * from ranked
        qualify row_number() over (partition by table_name order by rank_in_group, md5(category_group)) <= $n
        order by table_name, category_group, rank_in_group
        """,
        {"city": city, "n": per_table},
    ).fetchall()
    columns = [d[0] for d in con.description]
    return [dict(zip(columns, r, strict=True)) for r in rows]


def distance_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    x = math.radians(lon2 - lon1) * math.cos(math.radians((lat1 + lat2) / 2))
    y = math.radians(lat2 - lat1)
    return 6371000 * math.hypot(x, y)


def bearing_deg(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """点 1 から点 2 への方位（北が 0、時計回り）"""
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dl = math.radians(lon2 - lon1)
    x = math.sin(dl) * math.cos(p2)
    y = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
    return (math.degrees(math.atan2(x, y)) + 360) % 360


def search_images(token: str, lat: float, lon: float) -> list[dict]:
    dlat = RADIUS_M / 111000
    dlon = RADIUS_M / (111000 * math.cos(math.radians(lat)))
    query = urlencode(
        {
            "bbox": f"{lon - dlon},{lat - dlat},{lon + dlon},{lat + dlat}",
            "fields": "id,captured_at,compass_angle,computed_geometry,thumb_1024_url",
            "limit": 200,
        }
    )
    request = Request(
        f"https://graph.mapillary.com/images?{query}", headers={"Authorization": f"OAuth {token}"}
    )
    for attempt in range(4):
        try:
            with urlopen(request, timeout=30) as response:
                return json.load(response).get("data", [])
        except Exception:
            time.sleep(2**attempt)
    raise RuntimeError("Mapillary の検索に失敗した")


def facing_images(store: dict, images: list[dict]) -> list[dict]:
    """店から RADIUS_M 以内で、カメラが店の方を向いている画像。撮影日の新しい順"""
    picked = []
    for image in images:
        geometry = image.get("computed_geometry") or {}
        coords = geometry.get("coordinates")
        angle = image.get("compass_angle")
        if not coords or angle is None:
            continue
        lon, lat = coords
        d = distance_m(store["latitude"], store["longitude"], lat, lon)
        if d > RADIUS_M:
            continue
        to_store = bearing_deg(lat, lon, store["latitude"], store["longitude"])
        if abs((to_store - angle + 540) % 360 - 180) > ANGLE_DEG:
            continue
        picked.append(
            {
                "image_id": image["id"],
                "captured_at": datetime.fromtimestamp(image["captured_at"] / 1000, UTC),
                "distance_m": round(d, 1),
                "url": image.get("thumb_1024_url"),
            }
        )
    return sorted(picked, key=lambda i: i["captured_at"], reverse=True)


def data_url(url: str) -> str:
    """画像をメモリに読み、data URL にする。ファイルには書かない"""
    with urlopen(Request(url), timeout=30) as response:
        return "data:image/jpeg;base64," + base64.b64encode(response.read()).decode()


def judge(store: dict, images: list[dict]) -> dict:
    content = [
        {
            "type": "text",
            "text": f"店名: {store['name']}\n業種: {store['category_group']}（{store['basic_category'] or '不明'}）\n"
            + "\n".join(
                f"写真 {n}: {i['captured_at']:%Y-%m-%d} 撮影、店から {i['distance_m']}m" for n, i in enumerate(images, 1)
            ),
        },
        *[{"type": "image_url", "image_url": {"url": data_url(i["url"])}} for i in images],
    ]
    body = {
        "messages": [{"role": "system", "content": SYSTEM}, {"role": "user", "content": content}],
        "max_tokens": 512,
        "temperature": 0,
        "response_format": {"type": "json_object"},
        "chat_template_kwargs": {"enable_thinking": False},
    }
    payload = json.dumps(body, ensure_ascii=False).encode()
    for attempt in range(4):
        # 画像を含む本文をファイルに書かずに渡すため、名前付きパイプから読ませる
        with tempfile.TemporaryDirectory() as d:
            fifo = os.path.join(d, "body.json")
            os.mkfifo(fifo)
            process = subprocess.Popen(
                ["cf", "ai", "run", MODEL, "--body", f"@{fifo}"],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            )
            writer = threading.Thread(target=lambda: Path(fifo).write_bytes(payload))
            writer.start()
            stdout, stderr = process.communicate(timeout=180)
            writer.join(timeout=10)
        if process.returncode == 0:
            return json.loads(stdout)
        time.sleep(2**attempt)
    raise RuntimeError(stderr.strip()[-500:])


def parse(response: dict) -> tuple[dict, dict]:
    result = response.get("result", response)
    usage = result.get("usage") or {}
    choice = (result.get("choices") or [{}])[0]
    text = (choice.get("message") or {}).get("content") or result.get("response") or ""
    if isinstance(text, dict):
        return text, usage
    start, end = text.find("{"), text.rfind("}")
    try:
        return json.loads(text[start : end + 1]), usage
    except ValueError:
        return {"judgment": "unknown", "reason": f"応答を読めなかった: {text[:100]}"}, usage


def yen(usage: dict) -> float:
    usd = (usage.get("prompt_tokens", 0) * USD_PER_M_INPUT + usage.get("completion_tokens", 0) * USD_PER_M_OUTPUT) / 1e6
    return usd * USD_JPY


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("database")
    parser.add_argument("--city", default="13212")
    parser.add_argument("--per-table", type=int, default=25)
    parser.add_argument("--max-yen", type=float, default=500)
    parser.add_argument("--csv", required=True)
    args = parser.parse_args()

    token = mapillary_token()
    stores = load_stores(args.database, args.city, args.per_table)
    print(f"stores: {len(stores)}", file=sys.stderr)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    spent = 0.0
    records = []
    for store in stores:
        nearby = facing_images(store, search_images(token, store["latitude"], store["longitude"]))
        recent = [i for i in nearby if i["captured_at"] >= SINCE][:MAX_IMAGES]
        record = {
            "poi_id": store["poi_id"],
            "table": store["table_name"],
            "status": store["status"],
            "name": store["name"],
            "category_group": store["category_group"],
            "nearby_years": sorted({i["captured_at"].year for i in nearby}),
            "images": [{"image_id": i["image_id"], "captured_at": i["captured_at"].isoformat()} for i in recent],
            "model": MODEL,
            "judgment": "no_image",
            "reason": None,
            "yen": 0.0,
            "judged_at": datetime.now(UTC).isoformat(),
        }
        if recent:
            if spent >= args.max_yen:
                print("上限に達したので判定を止める", file=sys.stderr)
                break
            answer, usage = parse(judge(store, recent))
            record["judgment"] = answer.get("judgment", "unknown")
            record["reason"] = answer.get("reason")
            record["evidence_image"] = answer.get("image_id")
            record["yen"] = round(yen(usage), 3)
            spent += record["yen"]
        records.append(record)
        with OUTPUT.open("a") as f:
            f.write(json.dumps(record, ensure_ascii=False) + "\n")
        print(f"{store['name']}: {record['judgment']}", file=sys.stderr)

    Path(args.csv).parent.mkdir(parents=True, exist_ok=True)
    with open(args.csv, "w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(
            ["table", "status", "category_group", "name", "judgment", "reason", "captured_at", "image_url_1",
             "image_url_2", "image_url_3", "answer"]
        )
        for r in records:
            urls = [f"https://www.mapillary.com/app/?pKey={i['image_id']}" for i in r["images"]]
            writer.writerow(
                [r["table"], r["status"], r["category_group"], r["name"], r["judgment"], r["reason"] or "",
                 r["images"][0]["captured_at"][:10] if r["images"] else "", *(urls + ["", "", ""])[:3], ""]
            )
    print(json.dumps({"stores": len(records), "yen": round(spent, 1)}))


if __name__ == "__main__":
    main()
