"""places.match_candidate の組を Cloudflare Workers AI で判定し、reference/places/ai_judgment.jsonl に書き足す。

    PYTHONPATH=. uv run python scripts/ai_judge.py <ビルドした DuckDB のファイル> [--cities 13102,13212] [--max-yen 5000]

台帳の 1 店ごとに、店名・住所・業種と、候補の Overture の行（名称・住所・分類・距離）を番号付きで渡し、
同じ店の番号か null を JSON で返させる。呼び出しは cf CLI（cf ai run）で、アカウントは
環境変数 CLOUDFLARE_ACCOUNT_ID で決まる。

判定は入力（モデル・プロンプトの版・渡した文面）のハッシュを key にして保存し、同じ key の店は呼ばない。
材料が変わって候補が入れ替わった店だけが呼び直しになる。
使った neurons を 1 行ごとに残し、合計が --max-yen を超えたら止める。円は 1,000 neurons = 0.011 USD、
1 USD = USD_JPY 円で換算する（無料枠は差し引かない）。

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

import duckdb

MODEL = os.environ.get("POI_AI_MODEL", "@cf/openai/gpt-oss-120b")
PROMPT_VERSION = "2"
OUTPUT = Path("reference/places/ai_judgment.jsonl")

USD_PER_1000_NEURONS = 0.011
USD_JPY = 150

# Workers AI のテキスト生成の上限（1 分あたり 300 回）より少し下で呼ぶ
REQUESTS_PER_MINUTE = 240

SYSTEM = """\
あなたは店舗データの名寄せを判定する。保健所の営業許可台帳の店 1 件と、その近くにある地図データの候補を渡す。
候補は近くにあるだけで、ほとんどは別の店である。同じ建物には別の店が何軒も入っている。
候補の名称が台帳の店名と同じ店を指すとき（表記の違いを除いて屋号が対応するとき）だけ、その番号を選ぶ。
屋号が対応する候補が無ければ null を返す。距離が近いこと、業種が似ていることは選ぶ理由にならない。
- 同じ店とみなす表記の違い: 日本語と英語・ローマ字（「麺屋ＮＯＢＵＮＡＧＡ」と「Nobunaga Ramen」）、法人名・支店名・業態の語の有無
- 同じ店とみなさない: 屋号の違う別の店、同じ建物の別のテナント、建物やモールそのもの、同じチェーンの別の支店
JSON だけを返す: {"name": 選んだ候補の名称 または null, "match": 番号 または null}"""


def load_stores(path: str, cities: list[str] | None) -> list[dict]:
    con = duckdb.connect(path, read_only=True)
    where = f"where city_code in ({', '.join(repr(c) for c in cities)})" if cities else ""
    rows = con.sql(
        f"""
        select
            registry_poi_id,
            any_value(city_code) as city_code,
            any_value(registry_name) as registry_name,
            any_value(registry_address) as registry_address,
            any_value(registry_business_types) as registry_business_types,
            list(struct_pack(
                overture_id, overture_name, overture_address, overture_basic_category, distance_m
            ) order by distance_m, overture_id) as candidates
        from places.match_candidate
        {where}
        group by registry_poi_id
        order by registry_poi_id
        """
    ).fetchall()
    columns = [
        "registry_poi_id",
        "city_code",
        "registry_name",
        "registry_address",
        "registry_business_types",
        "candidates",
    ]
    return [dict(zip(columns, row)) for row in rows]


def prompt(store: dict) -> str:
    lines = [
        "台帳の店: "
        + " / ".join(
            v or "不明" for v in (store["registry_name"], store["registry_address"], store["registry_business_types"])
        ),
        "候補:",
    ]
    for i, c in enumerate(store["candidates"], start=1):
        lines.append(
            f"{i}. {c['overture_name'] or '不明'} / {c['overture_address'] or '住所不明'}"
            f" / {c['overture_basic_category'] or '分類不明'} / {round(c['distance_m'])}m"
        )
    return "\n".join(lines)


def key_of(user: str) -> str:
    return hashlib.sha256("\n".join([MODEL, PROMPT_VERSION, SYSTEM, user]).encode()).hexdigest()


def call(user: str) -> dict:
    body = {
        # qwen3 は考える過程を出力に書くので、/no_think で止める
        "messages": [
            {"role": "system", "content": SYSTEM},
            {"role": "user", "content": user + (" /no_think" if "qwen3" in MODEL else "")},
        ],
        "max_tokens": 1024,
        "temperature": 0,
        "response_format": {"type": "json_object"},
    }
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
        json.dump(body, f, ensure_ascii=False)
    try:
        for attempt in range(5):
            result = subprocess.run(
                ["cf", "ai", "run", MODEL, "--body", f"@{f.name}"], capture_output=True, text=True, timeout=120
            )
            if result.returncode == 0:
                return json.loads(result.stdout)
            # 上限に当たったときと一時的な失敗は、間を空けて呼び直す
            time.sleep(2**attempt)
        raise RuntimeError(result.stderr.strip()[-500:])
    finally:
        os.unlink(f.name)


def parse_match(content: str, candidates: list[dict]) -> str | None:
    value = json.loads(content).get("match")
    if value is None or value == "null":
        return None
    index = int(value)
    if not 1 <= index <= len(candidates):
        raise ValueError(f"match {index} is out of range")
    return candidates[index - 1]["overture_id"]


def yen(neurons: float) -> float:
    return neurons / 1000 * USD_PER_1000_NEURONS * USD_JPY


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("database")
    parser.add_argument("--cities", help="区市町村コード（5 桁）のカンマ区切り。省略すると全件")
    parser.add_argument("--max-yen", type=float, default=5000, help="この回で使う額の上限")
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
        user = prompt(store)
        key = key_of(user)
        if key not in done:
            todo.append((store, user, key))
    print(f"stores: {len(stores)}, already judged: {len(stores) - len(todo)}, to judge: {len(todo)}", file=sys.stderr)

    lock = threading.Lock()
    spent = {"neurons": 0.0, "prompt_tokens": 0, "completion_tokens": 0, "judged": 0, "failed": 0}
    interval = 60 / REQUESTS_PER_MINUTE
    next_slot = [time.monotonic()]

    def judge(item: tuple[dict, str, str]) -> None:
        store, user, key = item
        with lock:
            if yen(spent["neurons"]) >= args.max_yen:
                return
            wait = next_slot[0] - time.monotonic()
            next_slot[0] = max(next_slot[0], time.monotonic()) + interval
        if wait > 0:
            time.sleep(wait)
        try:
            response = call(user)
            usage = response.get("usage", {})
            content = response["choices"][0]["message"]["content"]
            match = parse_match(content, store["candidates"])
        except Exception as exc:  # 1 店の失敗で全体を止めない。次の実行で呼び直しになる
            with lock:
                spent["failed"] += 1
            print(f"failed {store['registry_poi_id']}: {exc}", file=sys.stderr)
            return
        row = {
            "key": key,
            "registry_poi_id": store["registry_poi_id"],
            "city_code": store["city_code"],
            "model": MODEL,
            "prompt_version": PROMPT_VERSION,
            "candidates": [c["overture_id"] for c in store["candidates"]],
            "match_overture_id": match,
            "response": content,
            "prompt_tokens": usage.get("prompt_tokens"),
            "completion_tokens": usage.get("completion_tokens"),
            "neurons": usage.get("neurons"),
            "judged_at": datetime.now(UTC).isoformat(timespec="seconds"),
        }
        with lock:
            with OUTPUT.open("a") as f:
                f.write(json.dumps(row, ensure_ascii=False) + "\n")
            spent["neurons"] += usage.get("neurons") or 0
            spent["prompt_tokens"] += usage.get("prompt_tokens") or 0
            spent["completion_tokens"] += usage.get("completion_tokens") or 0
            spent["judged"] += 1
            if spent["judged"] % 500 == 0:
                print(f"judged {spent['judged']}, neurons {spent['neurons']:.0f}", file=sys.stderr)

    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        list(pool.map(judge, todo))

    spent["yen"] = round(yen(spent["neurons"]), 1)
    print(json.dumps(spent, ensure_ascii=False))


if __name__ == "__main__":
    main()
