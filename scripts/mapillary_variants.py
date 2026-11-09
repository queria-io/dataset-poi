"""scripts/mapillary_trial.py の 50 店で、Mapillary の画像の選び方を 3 通りに変えて判定し直し、判定の付いた割合を比べる。

    PYTHONPATH=. uv run --with pillow python scripts/mapillary_variants.py <ビルドした DuckDB のファイル> --max-yen 500

対象は reference/places/mapillary_trial.jsonl の table が public / unverified の店（50 店の試行と同じ店）。
どの選び方も 2024 年以降の画像だけを、撮影日の新しい順に最大 3 枚使う。
- approach: 店から 20〜60m 手前で、カメラの向きから見て店が ±35 度の斜め前にある画像。前方を撮る車載カメラでは、
  店の真横より手前の方が看板が正面に近い角度で写る
- pano: 店から 30m 以内の 360 度画像（is_pano）を 2048px で読み、店の方向を中心に横 90 度ぶんを切り出す
- highres: 元の選び方（30m 以内・店の方向 ±60 度）のまま、1024px でなく 2048px の画像を使う
画像はメモリの上だけで扱い、ファイルに保存しない。結果は reference/places/mapillary_variants.jsonl に書き足す
（image_id・撮影日・判定・理由だけ）。

ビルドの一部ではない。公開するものは何も書かない。
"""

import argparse
import base64
import io
import json
import math
import sys
from datetime import UTC, datetime
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen

import duckdb
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
import mapillary_trial as mt  # noqa: E402

OUTPUT = Path("reference/places/mapillary_variants.jsonl")
FIELDS = "id,captured_at,compass_angle,computed_geometry,is_pano,thumb_1024_url,thumb_2048_url"


def search(token: str, lat: float, lon: float, radius_m: float) -> list[dict]:
    dlat = radius_m / 111000
    dlon = radius_m / (111000 * math.cos(math.radians(lat)))
    query = urlencode(
        {"bbox": f"{lon - dlon},{lat - dlat},{lon + dlon},{lat + dlat}", "fields": FIELDS, "limit": 500}
    )
    request = Request(f"https://graph.mapillary.com/images?{query}", headers={"Authorization": f"OAuth {token}"})
    with urlopen(request, timeout=30) as response:
        return json.load(response).get("data", [])


def geometry(store: dict, image: dict) -> tuple[float, float] | None:
    """(店までの距離 m, カメラの向きと店の方向の差 度)。座標か向きが無ければ None"""
    coords = (image.get("computed_geometry") or {}).get("coordinates")
    angle = image.get("compass_angle")
    if not coords or angle is None:
        return None
    lon, lat = coords
    d = mt.distance_m(lat, lon, store["latitude"], store["longitude"])
    to_store = mt.bearing_deg(lat, lon, store["latitude"], store["longitude"])
    return d, (to_store - angle + 540) % 360 - 180


def recent(images: list[dict]) -> list[dict]:
    images = [i for i in images if datetime.fromtimestamp(i["captured_at"] / 1000, UTC) >= mt.SINCE]
    return sorted(images, key=lambda i: i["captured_at"], reverse=True)[: mt.MAX_IMAGES]


def pick(variant: str, store: dict, images: list[dict]) -> list[dict]:
    picked = []
    for image in images:
        g = geometry(store, image)
        if g is None:
            continue
        d, diff = g
        if variant == "approach" and 20 <= d <= 60 and abs(diff) <= 35 and not image.get("is_pano"):
            picked.append({**image, "_diff": diff, "_d": d})
        elif variant == "pano" and d <= 30 and image.get("is_pano"):
            picked.append({**image, "_diff": diff, "_d": d})
        elif variant == "highres" and d <= 30 and abs(diff) <= mt.ANGLE_DEG:
            picked.append({**image, "_diff": diff, "_d": d})
    return recent(picked)


def image_data_url(variant: str, image: dict) -> str:
    url = image.get("thumb_2048_url") if variant in ("pano", "highres") else image.get("thumb_1024_url")
    with urlopen(Request(url), timeout=60) as response:
        raw = response.read()
    if variant == "pano":
        # 正距円筒の画像の中央がカメラの向き。店の方向を中心に横 90 度ぶんを切り出す
        pano = Image.open(io.BytesIO(raw))
        width, height = pano.size
        center = (0.5 + image["_diff"] / 360) * width
        half = width / 8
        left = int(center - half) % width
        strip = Image.new("RGB", (int(half * 2), height))
        for x in range(int(half * 2)):
            strip.paste(pano.crop(((left + x) % width, 0, (left + x) % width + 1, height)), (x, 0))
        top, bottom = int(height * 0.25), int(height * 0.75)
        out = io.BytesIO()
        strip.crop((0, top, strip.width, bottom)).save(out, format="JPEG", quality=85)
        raw = out.getvalue()
    return "data:image/jpeg;base64," + base64.b64encode(raw).decode()


def judge(variant: str, store: dict, images: list[dict]) -> tuple[dict, dict]:
    mt.data_url = lambda url: url  # 下で data URL を作って渡すので、mt.judge の中では読み直さない
    items = [
        {
            "url": image_data_url(variant, i),
            "captured_at": datetime.fromtimestamp(i["captured_at"] / 1000, UTC),
            "distance_m": round(i["_d"], 1),
        }
        for i in images
    ]
    return mt.parse(mt.judge(store, items))


def load_stores(path: str) -> list[dict]:
    trial = [json.loads(l) for l in mt.OUTPUT.open()]
    ids = list(dict.fromkeys(r["poi_id"] for r in trial if r["table"] in ("public", "unverified")))
    con = duckdb.connect(path, read_only=True)
    rows = con.execute(
        """
        select poi_id, name, category_group, basic_category, latitude, longitude,
            case when publish_basis is null then 'unverified' else 'public' end as table_name
        from places.int_place_all where list_contains($ids, poi_id)
        """,
        {"ids": ids},
    ).fetchall()
    columns = [d[0] for d in con.description]
    return [dict(zip(columns, r, strict=True)) for r in rows]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("database")
    parser.add_argument("--max-yen", type=float, default=500)
    args = parser.parse_args()
    token = mt.mapillary_token()
    stores = load_stores(args.database)
    print(f"stores: {len(stores)}", file=sys.stderr)
    spent = 0.0
    summary: dict[str, dict[str, int]] = {}
    for store in stores:
        nearby = search(token, store["latitude"], store["longitude"], 60)
        for variant in ("approach", "pano", "highres"):
            images = pick(variant, store, nearby)
            record = {
                "poi_id": store["poi_id"],
                "table": store["table_name"],
                "name": store["name"],
                "category_group": store["category_group"],
                "variant": variant,
                "images": [
                    {"image_id": i["id"], "captured_at": datetime.fromtimestamp(i["captured_at"] / 1000, UTC).isoformat()}
                    for i in images
                ],
                "model": mt.MODEL,
                "judgment": "no_image",
                "reason": None,
                "yen": 0.0,
                "judged_at": datetime.now(UTC).isoformat(),
            }
            if images and spent < args.max_yen:
                try:
                    answer, usage = judge(variant, store, images)
                    record["judgment"] = answer.get("judgment", "unknown")
                    record["reason"] = answer.get("reason")
                    record["yen"] = round(mt.yen(usage), 3)
                    spent += record["yen"]
                except Exception as exc:  # 1 枚の読み込みの失敗で全体を止めない
                    record["judgment"] = "error"
                    record["reason"] = f"{type(exc).__name__}: {str(exc)[:120]}"
            with OUTPUT.open("a") as f:
                f.write(json.dumps(record, ensure_ascii=False) + "\n")
            counts = summary.setdefault(variant, {})
            counts[record["judgment"]] = counts.get(record["judgment"], 0) + 1
            print(f"{variant} {store['name']}: {record['judgment']}", file=sys.stderr)
    print(json.dumps({"yen": round(spent, 1), "summary": summary}, ensure_ascii=False))


if __name__ == "__main__":
    main()
