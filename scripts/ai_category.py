"""店の業種を Cloudflare Workers AI で付け直し、reference/places/ai_category.jsonl に書き足す。

    PYTHONPATH=. uv run python scripts/ai_category.py <ビルドした DuckDB のファイル> [--cities 13212] [--max-yen 500]

対象は places.int_place_all のうち、台帳の無い店（Overture・AllThePlaces だけの店）と、台帳の業種が飲食店営業か
空の店（台帳の業種は「一般飲食店」や細分の無い「飲食店営業」が多く、カフェかラーメン店かが分からない）。店名・地図データの名称と分類・
台帳の業種・Web サイトの URL と生死を渡し、利用者向けの分類（category_group）・産業分類の中分類（industry_code）・
飲食の細分類（food_kind）を JSON で返させる。呼び出しは cf CLI（cf ai run）で、アカウントは環境変数
CLOUDFLARE_ACCOUNT_ID で決まる。1 回の呼び出しで BATCH 店をまとめて渡す。

判定は入力（モデル・プロンプトの版・渡した文面）のハッシュを key にして保存し、同じ key の店は呼ばない。
使った neurons を残し、合計が --max-yen を超えたら止める。円の換算は scripts/ai_judge.py と同じ。

ビルドの一部ではない。公開するものは何も書かない。
"""

import argparse
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime
from pathlib import Path
from urllib.parse import urlparse

import duckdb

MODEL = os.environ.get("POI_AI_MODEL", "@cf/openai/gpt-oss-120b")
PROMPT_VERSION = "1"
OUTPUT = Path("reference/places/ai_category.jsonl")
BATCH = 10

USD_PER_1000_NEURONS = 0.011
USD_JPY = 150
REQUESTS_PER_MINUTE = 240

CATEGORY_GROUPS = [
    "飲食",
    "食料品小売",
    "その他小売",
    "理美容",
    "クリーニング",
    "自動車",
    "宿泊",
    "医療",
    "介護福祉",
    "教育",
    "娯楽",
    "金融",
    "生活サービス",
    "公共",
    "その他",
]
INDUSTRY_CODES = {
    "56": "各種商品小売業（百貨店・総合スーパー・100円ショップ）",
    "57": "織物・衣服・身の回り品小売業",
    "58": "飲食料品小売業（スーパー・コンビニ・菓子・パン・酒・食料品）",
    "59": "機械器具小売業（自動車・自転車・家電・携帯電話）",
    "60": "その他の小売業（家具・雑貨・医薬品・化粧品・書籍・花・ガソリンスタンド・ホームセンター）",
    "62": "銀行業",
    "63": "協同組織金融業（信用金庫・農協）",
    "64": "貸金業・質屋",
    "66": "補助的金融業（両替・ATM 以外の金融の補助）",
    "67": "保険業（代理店を含む）",
    "68": "不動産取引業",
    "69": "不動産賃貸業・管理業",
    "70": "物品賃貸業（レンタカー・レンタル）",
    "72": "専門サービス業（士業・デザイン・写真）",
    "74": "技術サービス業（獣医・建築設計・測量）",
    "75": "宿泊業",
    "76": "飲食店",
    "77": "持ち帰り・配達飲食サービス業（弁当・宅配）",
    "78": "洗濯・理容・美容・浴場業（クリーニング・美容院・理容・ネイル・エステ・銭湯）",
    "79": "その他の生活関連サービス業（旅行代理店・冠婚葬祭・写真館・家事サービス）",
    "80": "娯楽業（スポーツ施設・フィットネス・カラオケ・ゲーム・パチンコ・映画館）",
    "81": "学校教育（幼稚園・小中高・大学・専門学校）",
    "82": "その他の教育・学習支援業（学習塾・教室・図書館・博物館・公民館）",
    "83": "医療業（病院・診療所・歯科・整骨院・鍼灸・マッサージ）",
    "84": "保健衛生",
    "85": "社会保険・社会福祉・介護事業（介護・保育所・障害福祉）",
    "86": "郵便局",
    "89": "自動車整備業",
    "94": "宗教（神社・寺院・教会）",
    "95": "その他のサービス業（集会場・と畜場）",
    "97": "国家公務",
    "98": "地方公務（市役所・警察・消防）",
}
FOOD_KINDS = [
    "カフェ・喫茶",
    "ラーメン",
    "そば・うどん",
    "寿司",
    "和食",
    "焼肉",
    "焼き鳥・串",
    "居酒屋",
    "バー・スナック",
    "中華",
    "洋食",
    "イタリアン",
    "フレンチ",
    "エスニック",
    "ファストフード",
    "ファミレス",
    "定食・食堂",
    "カレー",
    "弁当・惣菜",
    "パン・スイーツ",
    "その他",
]

SYSTEM = (
    "あなたは店舗データの業種を判定する。店の情報を番号付きで複数渡す。"
    "店名・地図データの名称と分類・保健所の台帳の業種・Web サイトの URL から、それぞれの店の業種を決める。\n"
    "- category: 次のどれか 1 つ。" + " / ".join(CATEGORY_GROUPS) + "\n"
    "- industry_code: 日本標準産業分類の中分類。次のどれか 1 つ。決められなければ null\n"
    + "\n".join(f"  {k}: {v}" for k, v in INDUSTRY_CODES.items())
    + "\n- food_kind: category が飲食のときだけ、次のどれか 1 つ。決められなければ その他。飲食でなければ null\n  "
    + " / ".join(FOOD_KINDS)
    + "\n分類の目安: 美容院・理容・ネイル・エステは理美容、クリーニング・コインランドリーはクリーニング、"
    "保育所・学童・学習塾・教室・学校は教育、介護・障害福祉は介護福祉、病院・診療所・歯科・薬局・整骨院は医療、"
    "スポーツ施設・カラオケは娯楽、自動車の販売・整備・ガソリンスタンドは自動車、士業・不動産・冠婚葬祭は生活サービス、"
    "役所・郵便局・警察・消防は公共、神社・寺院・会社の事務所・団体はその他。\n"
    "台帳の業種「一般飲食店」は業態を表さないので、店名と地図データから決める。"
    "店名だけで決まらないときは地図データの分類を優先する。\n"
    'JSON だけを返す: {"stores": [{"no": 番号, "category": ..., "industry_code": ..., "food_kind": ...}, ...]}'
)


def load_stores(path: str, cities: list[str] | None) -> list[dict]:
    con = duckdb.connect(path, read_only=True)
    city = f"and city_code in ({', '.join(repr(c) for c in cities)})" if cities else ""
    rows = con.sql(
        f"""
        select poi_id, city_code, name, overture_name, basic_category, business_types,
            websites, website_final_url, website_status
        from places.int_place_all
        where (registry_kinds is null or business_types is null or business_types like '%飲食店営業%')
            and status <> 'closed' {city}
        order by poi_id
        """
    ).fetchall()
    columns = [
        "poi_id",
        "city_code",
        "name",
        "overture_name",
        "basic_category",
        "business_types",
        "websites",
        "website_final_url",
        "website_status",
    ]
    return [dict(zip(columns, row)) for row in rows]


def describe(store: dict) -> str:
    """1 店の文面。番号は付けない（key を番号に依らせないため）"""
    site = store["website_final_url"] or (store["websites"] or "").split(" ")[0]
    host = urlparse(site).netloc + urlparse(site).path.rstrip("/") if site else ""
    parts = [f"店名: {store['name'] or '不明'}"]
    if store["overture_name"] and store["overture_name"] != store["name"]:
        parts.append(f"地図データの名称: {store['overture_name']}")
    if store["basic_category"]:
        parts.append(f"地図データの分類: {store['basic_category']}")
    if store["business_types"]:
        parts.append(f"台帳の業種: {store['business_types']}")
    if host:
        parts.append(
            f"Web サイト: {host}"
            + (" (開かない)" if store["website_status"] == "not_found" else "")
        )
    return " / ".join(parts)


def key_of(text: str) -> str:
    return hashlib.sha256(
        f"{MODEL}\n{PROMPT_VERSION}\n{SYSTEM}\n{text}".encode()
    ).hexdigest()


def call(user: str) -> dict:
    body = {
        "messages": [
            {"role": "system", "content": SYSTEM},
            {"role": "user", "content": user},
        ],
        "max_tokens": 4096,
        "temperature": 0,
        "response_format": {"type": "json_object"},
    }
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
        json.dump(body, f, ensure_ascii=False)
    try:
        for attempt in range(5):
            result = subprocess.run(
                ["cf", "ai", "run", MODEL, "--body", f"@{f.name}"],
                check=False,
                capture_output=True,
                text=True,
                timeout=180,
            )
            if result.returncode == 0:
                return json.loads(result.stdout)
            time.sleep(2**attempt)
        raise RuntimeError(result.stderr.strip()[-500:])
    finally:
        os.unlink(f.name)


def parse(content: str, size: int) -> dict[int, dict]:
    """番号ごとの判定。決められた値の外は NULL にする"""
    out = {}
    for item in json.loads(content).get("stores", []):
        no = int(item.get("no"))
        if not 1 <= no <= size:
            continue
        category = (
            item.get("category") if item.get("category") in CATEGORY_GROUPS else None
        )
        code = (
            str(item.get("industry_code"))
            if str(item.get("industry_code")) in INDUSTRY_CODES
            else None
        )
        food = (
            item.get("food_kind")
            if category == "飲食" and item.get("food_kind") in FOOD_KINDS
            else None
        )
        out[no] = {"category_group": category, "industry_code": code, "food_kind": food}
    return out


def yen(neurons: float) -> float:
    return neurons / 1000 * USD_PER_1000_NEURONS * USD_JPY


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("database")
    parser.add_argument(
        "--cities", help="区市町村コード（5 桁）のカンマ区切り。省略すると全件"
    )
    parser.add_argument(
        "--max-yen", type=float, default=500, help="この回で使う額の上限"
    )
    parser.add_argument("--workers", type=int, default=8)
    args = parser.parse_args()
    if not os.environ.get("CLOUDFLARE_ACCOUNT_ID"):
        sys.exit("CLOUDFLARE_ACCOUNT_ID is not set")

    done: set[str] = set()
    if OUTPUT.exists():
        done = {json.loads(line)["key"] for line in OUTPUT.open() if line.strip()}

    stores = load_stores(args.database, args.cities.split(",") if args.cities else None)
    todo = []
    for store in stores:
        text = describe(store)
        key = key_of(text)
        if key not in done:
            todo.append((store, text, key))
    batches = [todo[i : i + BATCH] for i in range(0, len(todo), BATCH)]
    print(
        f"stores: {len(stores)}, already judged: {len(stores) - len(todo)}, to judge: {len(todo)}",
        file=sys.stderr,
    )

    lock = threading.Lock()
    spent = {
        "neurons": 0.0,
        "prompt_tokens": 0,
        "completion_tokens": 0,
        "judged": 0,
        "failed": 0,
    }
    interval = 60 / REQUESTS_PER_MINUTE
    next_slot = [time.monotonic()]

    def judge(batch: list[tuple[dict, str, str]]) -> None:
        with lock:
            if yen(spent["neurons"]) >= args.max_yen:
                return
            wait = next_slot[0] - time.monotonic()
            next_slot[0] = max(next_slot[0], time.monotonic()) + interval
        if wait > 0:
            time.sleep(wait)
        user = "\n".join(
            f"{i}. {text}" for i, (_, text, _) in enumerate(batch, start=1)
        )
        try:
            response = call(user)
            usage = response.get("usage", {})
            content = response["choices"][0]["message"]["content"]
            result = parse(content, len(batch))
        # 1 回の失敗で全体を止めない。次の実行で呼び直しになる
        except (
            RuntimeError,
            ValueError,
            KeyError,
            TypeError,
            subprocess.TimeoutExpired,
        ) as exc:
            with lock:
                spent["failed"] += len(batch)
            print(f"failed {batch[0][0]['poi_id']}: {exc}", file=sys.stderr)
            return
        now = datetime.now(UTC).isoformat(timespec="seconds")
        rows = [
            {
                "key": key,
                "poi_id": store["poi_id"],
                "city_code": store["city_code"],
                "model": MODEL,
                "prompt_version": PROMPT_VERSION,
                "input": text,
                **result[i],
                "judged_at": now,
            }
            for i, (store, text, key) in enumerate(batch, start=1)
            if i in result
        ]
        with lock:
            with OUTPUT.open("a") as f:
                for row in rows:
                    f.write(json.dumps(row, ensure_ascii=False) + "\n")
            spent["neurons"] += usage.get("neurons") or 0
            spent["prompt_tokens"] += usage.get("prompt_tokens") or 0
            spent["completion_tokens"] += usage.get("completion_tokens") or 0
            spent["judged"] += len(rows)
            spent["failed"] += len(batch) - len(rows)

    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        list(pool.map(judge, batches))

    spent["yen"] = round(yen(spent["neurons"]), 1)
    print(json.dumps(spent, ensure_ascii=False))


if __name__ == "__main__":
    main()
