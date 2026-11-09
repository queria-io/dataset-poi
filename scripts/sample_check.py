"""公開の places.place から層ごとに店を抜き取り、人が営業しているかを確かめるための CSV を書く。

    PYTHONPATH=. uv run python scripts/sample_check.py <ビルドした DuckDB のファイル> --city 13212 --per-stratum 40 \
        --csv <出力先> [--mapillary --max-yen 500]

層（stratum）は次の 6 つ。層ごとに poi_id のハッシュの順で --per-stratum 件を取る（同じビルドなら同じ行が選ばれる）。
- food_confirmed: 飲食で、台帳と Overture の両方にある店（status = confirmed）
- food_registry_only: 飲食で、台帳だけにある店（status = registry_only）
- grocery: 食料品小売
- beauty: 理美容
- care_childcare: 産業分類 85（介護サービス事業所・保育所・児童館・子育て施設）
- public: 公共

--mapillary を付けると、scripts/mapillary_trial.py と同じやり方で Mapillary の画像を探して判定し、判定と画像ページの
URL を列に入れる。座標は Overture の位置か、町字の代表点より細かい台帳の座標だけを使う。判定は
reference/places/mapillary_trial.jsonl にも書き足す。

人が埋める列は answer（open / closed / other_store / unknown）と answer_url（確かめた公式サイト・SNS・画像の URL）と note。
ビルドの一部ではない。公開するものは何も書かない。
"""

import argparse
import csv
import json
import sys
from datetime import UTC, datetime
from pathlib import Path

import duckdb

sys.path.insert(0, str(Path(__file__).parent))
import mapillary_trial as mt  # noqa: E402

STRATA = """
case
    when category_group = '飲食' and status = 'confirmed' then 'food_confirmed'
    when category_group = '飲食' and status = 'registry_only' then 'food_registry_only'
    when category_group = '食料品小売' then 'grocery'
    when category_group = '理美容' then 'beauty'
    when industry_code = '85' then 'care_childcare'
    when category_group = '公共' then 'public'
end
"""


def load_sample(path: str, city: str, per_stratum: int) -> list[dict]:
    con = duckdb.connect(path, read_only=True)
    rows = con.execute(
        f"""
        with s as (
            -- place は台帳の座標の粗さを持たないので、台帳の店から引く
            select {STRATA} as stratum, p.*, coalesce(r.is_coarse_location, false) as registry_location_is_coarse
            from places.place as p
            left join (
                select md5('registry:' || establishment_id) as poi_id, is_coarse_location
                from places.int_registry_establishment
            ) as r using (poi_id)
            where p.city_code = $city and p.status <> 'closed'
        )
        select
            stratum, poi_id, status, publish_basis, array_to_string(evidence, ', ') as evidence, category_group,
            basic_category,
            industry_code, name, address, building, phone, business_types, websites, overture_name,
            permit_date_latest, opened_on, latitude, longitude, location_source, registry_location_is_coarse,
            alltheplaces_brand, website_status
        from s
        where stratum is not null
        qualify row_number() over (partition by stratum order by md5(poi_id || ':sample-2026-11')) <= $n
        order by stratum, md5(poi_id || ':sample-2026-11')
        """,
        {"city": city, "n": per_stratum},
    ).fetchall()
    columns = [d[0] for d in con.description]
    return [dict(zip(columns, r, strict=True)) for r in rows]


def mapillary(stores: list[dict], max_yen: float) -> None:
    token = mt.mapillary_token()
    spent = 0.0
    for store in stores:
        store["mapillary_judgment"] = ""
        store["mapillary_reason"] = ""
        store["mapillary_urls"] = []
        store["mapillary_captured_at"] = ""
        usable = store["location_source"] == "overture" or (
            store["location_source"] == "registry" and not store["registry_location_is_coarse"]
        )
        if not usable or store["latitude"] is None:
            store["mapillary_judgment"] = "no_location"
            continue
        nearby = mt.facing_images(store, mt.search_images(token, store["latitude"], store["longitude"]))
        recent = [i for i in nearby if i["captured_at"] >= mt.SINCE][: mt.MAX_IMAGES]
        record = {
            "poi_id": store["poi_id"],
            "table": "sample",
            "status": store["status"],
            "name": store["name"],
            "category_group": store["category_group"],
            "nearby_years": sorted({i["captured_at"].year for i in nearby}),
            "images": [{"image_id": i["image_id"], "captured_at": i["captured_at"].isoformat()} for i in recent],
            "model": mt.MODEL,
            "judgment": "no_image",
            "reason": None,
            "yen": 0.0,
            "judged_at": datetime.now(UTC).isoformat(),
        }
        if recent and spent < max_yen:
            answer, usage = mt.parse(mt.judge(store, recent))
            record["judgment"] = answer.get("judgment", "unknown")
            record["reason"] = answer.get("reason")
            record["yen"] = round(mt.yen(usage), 3)
            spent += record["yen"]
        with mt.OUTPUT.open("a") as f:
            f.write(json.dumps(record, ensure_ascii=False) + "\n")
        store["mapillary_judgment"] = record["judgment"]
        store["mapillary_reason"] = record["reason"] or ""
        store["mapillary_urls"] = [f"https://www.mapillary.com/app/?pKey={i['image_id']}" for i in record["images"]]
        store["mapillary_captured_at"] = record["images"][0]["captured_at"][:10] if record["images"] else ""
        print(f"{store['stratum']} {store['name']}: {record['judgment']}", file=sys.stderr)
    print(json.dumps({"mapillary_yen": round(spent, 1)}), file=sys.stderr)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("database")
    parser.add_argument("--city", default="13212")
    parser.add_argument("--per-stratum", type=int, default=40)
    parser.add_argument("--csv", required=True)
    parser.add_argument("--mapillary", action="store_true")
    parser.add_argument("--max-yen", type=float, default=500)
    args = parser.parse_args()

    stores = load_sample(args.database, args.city, args.per_stratum)
    if args.mapillary:
        mapillary(stores, args.max_yen)

    Path(args.csv).parent.mkdir(parents=True, exist_ok=True)
    columns = [
        "stratum", "poi_id", "status", "publish_basis", "evidence", "category_group", "industry_code", "name",
        "address", "building", "phone", "business_types", "websites", "overture_name", "permit_date_latest",
        "opened_on", "latitude", "longitude", "location_source", "alltheplaces_brand", "website_status",
    ]
    with open(args.csv, "w", newline="") as f:
        writer = csv.writer(f)
        extra = ["mapillary_judgment", "mapillary_reason", "mapillary_captured_at", "mapillary_url_1",
                 "mapillary_url_2", "mapillary_url_3"] if args.mapillary else []
        writer.writerow(columns + extra + ["answer", "answer_url", "note"])
        for s in stores:
            row = [s[c] if s[c] is not None else "" for c in columns]
            if args.mapillary:
                urls = (s["mapillary_urls"] + ["", "", ""])[:3]
                row += [s["mapillary_judgment"], s["mapillary_reason"], s["mapillary_captured_at"], *urls]
            writer.writerow(row + ["", "", ""])
    counts: dict[str, int] = {}
    for s in stores:
        counts[s["stratum"]] = counts.get(s["stratum"], 0) + 1
    print(json.dumps({"rows": len(stores), "strata": counts}, ensure_ascii=False))


if __name__ == "__main__":
    main()
