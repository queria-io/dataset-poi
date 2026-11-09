"""店の公式サイトを読み、店が営業しているかを判定する試行。

    PYTHONPATH=. uv run python scripts/site_check.py <ビルドした DuckDB のファイル> --city 13212 --max-yen 500 \
        [--table place_unverified | place]

対象は指定した区市町村の --table の行（既定は非公開の place_unverified）の Web サイトのうち、口コミ・予約・SNS の載せ先でない URL
（scripts/check_websites.py の SKIPPED_HOSTS）。1 ホスト 1 秒 1 回まで、robots.txt で禁じられたページは読まない。

ページの本文から次を取る。本文はメモリの上だけで扱い、保存しない。
- name_hit / phone_hit / address_hit: 店名（空白・記号を除いて 4 文字以上の部分）、電話番号（数字だけ）、
  住所の町名がページにあるか。どれかがあれば「店のページ」とみなす
- closure: 閉店・閉院・閉業・営業終了・廃業・移転の語。語の前後 80 文字を抜き出す
- latest_date: 本文の日付（西暦・令和）と Last-Modified のうち、今日以前で一番新しいもの

判定（仮の閾値。docs/design.md の「営業の確認の規則（案）」）
- open: 店のページで、閉店・移転の語が無く、latest_date が 12 か月以内
- closed / moved: 閉店・移転の語があり、それがこの店のことだと AI が判定した
- unknown: それ以外（店のページでない、日付が無いか古い、読めない、robots.txt で禁じられた）
閉店・移転の語があるページだけを AI（cf ai run）に読ませる。渡すのは店名・住所と、語の前後の抜き出しだけ。

記録は reference/places/site_check.jsonl に、URL・取得日・判定・根拠の抜き出し（120 文字まで）だけを書く。
ビルドの一部ではない。公開するものは何も書かない。
"""

import argparse
import json
import re
import subprocess
import sys
import threading
import time
import unicodedata
import urllib.robotparser
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, date, datetime, timedelta
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import Request, urlopen

import duckdb

sys.path.insert(0, str(Path(__file__).parent))
from check_websites import USER_AGENT, is_skipped, registrable  # noqa: E402

MODEL = "@cf/qwen/qwen3.8-27b"
OUTPUT = Path("reference/places/site_check.jsonl")
TIMEOUT = 20
MAX_BYTES = 2_000_000
RECENT_DAYS = 365
USD_PER_M_INPUT = 0.45
USD_PER_M_OUTPUT = 3.2
USD_JPY = 150

CLOSURE = re.compile(r"閉店|閉院|閉業|営業終了|営業を終了|廃業|移転")
DATE_PATTERNS = [
    re.compile(r"(20\d{2})\s*[年/.\-]\s*(\d{1,2})\s*[月/.\-]\s*(\d{1,2})"),
    re.compile(r"(20\d{2})\s*年\s*(\d{1,2})\s*月"),
]
REIWA = re.compile(r"令和\s*(\d{1,2}|元)\s*年\s*(\d{1,2})\s*月")

SYSTEM = """\
店の公式サイトの文章の抜き出しと、店名・住所を渡す。抜き出しには「閉店」「移転」などの語が含まれている。
その語がこの店（店名・住所の店）のことを言っているかを判定する。
- closed: この店が閉店・閉院・営業終了した（する）
- moved: この店が別の場所に移転した（する）
- open: 語は別の店や過去の出来事・一般的な文脈のもので、この店は営業している
- unknown: 決められない
JSON だけを返す: {"status": "closed" | "moved" | "open" | "unknown", "evidence": "根拠の文を 60 文字まで"}"""


class TextParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.parts: list[str] = []
        self.skip = 0

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style", "noscript"):
            self.skip += 1

    def handle_endtag(self, tag):
        if tag in ("script", "style", "noscript") and self.skip:
            self.skip -= 1

    def handle_data(self, data):
        if not self.skip:
            self.parts.append(data)


def norm(s: str) -> str:
    s = unicodedata.normalize("NFKC", s or "").lower()
    return re.sub(r"[\s\W_]", "", s)


def decode(raw: bytes, content_type: str) -> str:
    m = re.search(r"charset=([\w\-]+)", content_type or "", re.I) or re.search(
        rb'charset=["\']?([\w\-]+)', raw[:4000], re.I
    )
    charsets = []
    if m:
        charsets.append(m.group(1).decode() if isinstance(m.group(1), bytes) else m.group(1))
    charsets += ["utf-8", "cp932", "euc-jp"]
    for cs in charsets:
        try:
            return raw.decode(cs)
        except (LookupError, UnicodeDecodeError):
            continue
    return raw.decode("utf-8", errors="replace")


def dates(text: str) -> list[date]:
    found = []
    for pattern in DATE_PATTERNS:
        for m in pattern.finditer(text):
            try:
                found.append(date(int(m.group(1)), int(m.group(2)), int(m.group(3)) if m.lastindex >= 3 else 1))
            except ValueError:
                pass
    for m in REIWA.finditer(text):
        year = 1 if m.group(1) == "元" else int(m.group(1))
        try:
            found.append(date(2018 + year, int(m.group(2)), 1))
        except ValueError:
            pass
    today = date.today()
    return [d for d in found if date(2000, 1, 1) <= d <= today]


class Fetcher:
    def __init__(self) -> None:
        self.lock = threading.Lock()
        self.host_locks: dict[str, threading.Lock] = {}
        self.host_last: dict[str, float] = {}
        self.robots: dict[str, urllib.robotparser.RobotFileParser | None] = {}

    def _wait(self, host: str) -> threading.Lock:
        with self.lock:
            return self.host_locks.setdefault(host, threading.Lock())

    def _get(self, url: str) -> tuple[int, bytes, str, str | None]:
        request = Request(url, headers={"User-Agent": USER_AGENT, "Accept": "text/html,*/*"})
        with urlopen(request, timeout=TIMEOUT) as response:
            return (
                response.status,
                response.read(MAX_BYTES),
                response.headers.get("Content-Type", ""),
                response.headers.get("Last-Modified"),
            )

    def allowed(self, url: str) -> bool:
        parts = urlsplit(url)
        origin = f"{parts.scheme}://{parts.netloc}"
        if origin not in self.robots:
            parser = urllib.robotparser.RobotFileParser()
            try:
                status, raw, _, _ = self._get(origin + "/robots.txt")
                parser.parse(decode(raw, "").splitlines() if status == 200 else [])
            except Exception:
                parser.parse([])
            self.robots[origin] = parser
        return self.robots[origin].can_fetch(USER_AGENT, url)

    def get(self, url: str):
        host = registrable(urlsplit(url).hostname or "")
        with self._wait(host):
            wait = self.host_last.get(host, 0) + 1 - time.monotonic()
            if wait > 0:
                time.sleep(wait)
            try:
                if not self.allowed(url):
                    return "robots_disallowed", None
                time.sleep(1)
                return "ok", self._get(url)
            except Exception as exc:
                return f"error: {type(exc).__name__}: {str(exc)[:80]}", None
            finally:
                self.host_last[host] = time.monotonic()


def ai(store: dict, snippets: list[str]) -> tuple[dict, float]:
    body = {
        "messages": [
            {"role": "system", "content": SYSTEM},
            {"role": "user", "content": f"店名: {store['name']}\n住所: {store['address']}\n抜き出し:\n" + "\n---\n".join(snippets)},
        ],
        "max_tokens": 256,
        "temperature": 0,
        "response_format": {"type": "json_object"},
        "chat_template_kwargs": {"enable_thinking": False},
    }
    for attempt in range(4):
        result = subprocess.run(
            ["cf", "ai", "run", MODEL, "--body", "@/dev/stdin"],
            input=json.dumps(body, ensure_ascii=False), capture_output=True, text=True, timeout=120,
        )
        if result.returncode == 0:
            break
        time.sleep(2**attempt)
    else:
        return {"status": "unknown", "evidence": "AI の呼び出しに失敗"}, 0.0
    response = json.loads(result.stdout)
    response = response.get("result", response)
    usage = response.get("usage") or {}
    text = ((response.get("choices") or [{}])[0].get("message") or {}).get("content") or ""
    yen = (usage.get("prompt_tokens", 0) * USD_PER_M_INPUT + usage.get("completion_tokens", 0) * USD_PER_M_OUTPUT) / 1e6 * USD_JPY
    try:
        return json.loads(text[text.find("{") : text.rfind("}") + 1]), yen
    except ValueError:
        return {"status": "unknown", "evidence": text[:60]}, yen


def load_targets(path: str, city: str, table: str) -> list[dict]:
    con = duckdb.connect(path, read_only=True)
    rows = con.execute(
        f"""
        select poi_id, name, overture_name, address, phone, category_group, websites, status
        from places.{table}
        where city_code = $city and websites is not null
        """,
        {"city": city},
    ).fetchall()
    columns = [d[0] for d in con.description]
    targets = []
    for r in rows:
        store = dict(zip(columns, r, strict=True))
        store["urls"] = [u for u in store["websites"].split(" ") if u and not is_skipped(urlsplit(u).hostname or "")]
        if store["urls"]:
            targets.append(store)
    return targets


def town_of(address: str | None) -> str | None:
    a = unicodedata.normalize("NFKC", address or "")
    m = re.search(r"日野市\s*([^\d\s-]+?)(?:\d|[一二三四五六七八九十]丁目|$)", a)
    return norm(m.group(1)) if m and len(norm(m.group(1))) >= 2 else None


def examine(store: dict, url: str, fetched) -> dict:
    status, payload = fetched
    record = {"poi_id": store["poi_id"], "url": url, "fetched_at": datetime.now(UTC).isoformat(), "fetch": status}
    # サイトが無くなった手がかり: ドメインが引けないか、トップページが 404・410
    record["site_gone"] = bool(
        status.startswith("error")
        and ("Name or service not known" in status or "nodename nor servname" in status or "getaddrinfo" in status
             or (("404" in status or "410" in status) and re.match(r"^https?://[^/]+/?$", url)))
    )
    if payload is None:
        record["judgment"] = "unknown"
        return record
    code, raw, content_type, last_modified = payload
    parser = TextParser()
    parser.feed(decode(raw, content_type))
    text = unicodedata.normalize("NFKC", " ".join(parser.parts))
    compact = norm(text)
    name = norm(store["name"])
    record["name_hit"] = bool(name) and (name in compact or (len(name) > 6 and name[:6] in compact))
    digits = re.sub(r"\D", "", store["phone"] or "")
    record["phone_hit"] = len(digits) >= 9 and digits[-8:] in re.sub(r"\D", "", text)
    town = town_of(store["address"])
    record["address_hit"] = bool(town) and town in compact
    found = dates(text)
    if last_modified:
        try:
            found.append(datetime.strptime(last_modified[5:16], "%d %b %Y").date())
        except ValueError:
            pass
    latest = max(found) if found else None
    record["latest_date"] = latest.isoformat() if latest else None
    record["closure_snippets"] = [
        text[max(0, m.start() - 80) : m.end() + 80].strip() for m in CLOSURE.finditer(text)
    ][:5]
    return record


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("database")
    parser.add_argument("--city", default="13212")
    parser.add_argument("--max-yen", type=float, default=500)
    parser.add_argument("--workers", type=int, default=8)
    parser.add_argument("--table", choices=["place_unverified", "place"], default="place_unverified")
    args = parser.parse_args()

    targets = load_targets(args.database, args.city, args.table)
    pairs = [(s, u) for s in targets for u in s["urls"]]
    print(f"stores: {len(targets)}, urls: {len(pairs)}", file=sys.stderr)
    fetcher = Fetcher()
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        records = list(pool.map(lambda p: examine(p[0], p[1], fetcher.get(p[1])), pairs))

    spent = 0.0
    recent_from = date.today() - timedelta(days=RECENT_DAYS)
    by_store: dict[str, list[dict]] = {}
    for store, record in zip((p[0] for p in pairs), records, strict=True):
        if record.get("judgment") is None:
            shop_page = record["name_hit"] or record["phone_hit"] or record["address_hit"]
            if record["closure_snippets"] and spent < args.max_yen:
                answer, yen = ai(store, record["closure_snippets"])
                spent += yen
                record["ai_status"] = answer.get("status")
                record["evidence"] = (answer.get("evidence") or "")[:120]
                record["judgment"] = answer.get("status") if answer.get("status") in ("closed", "moved") else None
            if record.get("judgment") is None:
                recent = record["latest_date"] and date.fromisoformat(record["latest_date"]) >= recent_from
                if shop_page and recent and record.get("ai_status") in (None, "open"):
                    record["judgment"] = "open"
                else:
                    record["judgment"] = "unknown"
                    record["unknown_reason"] = (
                        "not_shop_page" if not shop_page else "no_recent_date" if not recent else "closure_unclear"
                    )
            if not record.get("evidence"):
                hits = [k for k in ("name_hit", "phone_hit", "address_hit") if record.get(k)]
                record["evidence"] = f"{', '.join(hits) or 'no_hit'}; latest {record['latest_date']}"
        record.pop("closure_snippets", None)
        by_store.setdefault(store["poi_id"], []).append(record)

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    order = {"closed": 0, "moved": 1, "open": 2, "unknown": 3}
    summary: dict[str, dict[str, int]] = {}
    with OUTPUT.open("a") as f:
        for store in targets:
            recs = by_store.get(store["poi_id"], [])
            for r in recs:
                f.write(json.dumps({**r, "table": args.table}, ensure_ascii=False) + "\n")
            # 1 店に URL が複数あるときは、閉店・移転 > 営業 > 不明 の順で採る
            store_judgment = min((r["judgment"] for r in recs), key=lambda j: order.get(j, 9), default="unknown")
            group = store["category_group"] or "(なし)"
            summary.setdefault(group, {})
            summary[group][store_judgment] = summary[group].get(store_judgment, 0) + 1
    print(json.dumps({"yen": round(spent, 2), "summary": summary}, ensure_ascii=False))


if __name__ == "__main__":
    main()
