"""営業中の行（confirmed）の Overture の Web サイトが今も開くかを確かめ、reference/places/website_check.jsonl に書き足す。

    PYTHONPATH=. uv run python scripts/check_websites.py <ビルドした DuckDB のファイル> [--max-age-days 30] [--cities 13212]

--cities を付けると、確かめる行をその区市町村に絞り、台帳と対応の付かない Overture の行（行だけで決まる除外の
理由の無いもの、places.int_overture_store）も確かめる。結果は place の unverified と place_excluded の closed_signal を決めるのに使う。

HEAD を送り、通らなければ GET を送る。リダイレクトはたどり、最後の URL のドメインも記録する。
status は次のどれか。
- ok: 2xx が返り、最後の URL のドメインが元と同じ
- domain_changed: 2xx が返ったが、別のドメインに飛ばされた（閉店した店のドメインが売られて別のサイトになる）
- not_found: 404 / 410、またはドメインが引けない
- error: それ以外（タイムアウト、5xx、403 など）。生死は決められない
- skipped: 口コミ・予約・SNS の載せ先のページ。店の生死を表さないので叩かない

URL をキーに保存し、--max-age-days より新しい結果がある URL は叩き直さない。
同じホストへは 1 秒に 1 回まで、全体の同時接続は --workers まで。

ビルドの一部ではない。公開するものは何も書かない。
"""

import argparse
import hashlib
import json
import socket
import ssl
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import Request, urlopen

import duckdb

OUTPUT = Path("reference/places/website_check.jsonl")
USER_AGENT = "dataset-poi website check (+https://github.com/queria-io/dataset-poi)"
TIMEOUT = 15

# 口コミ・予約・SNS・リンク集など、店の生死を表さない載せ先
SKIPPED_HOSTS = (
    "tabelog.com",
    "gnavi.co.jp",
    "hotpepper.jp",
    "retty.me",
    "hitosara.com",
    "tablecheck.com",
    "ikyu.com",
    "instagram.com",
    "facebook.com",
    "twitter.com",
    "x.com",
    "line.me",
    "lin.ee",
    "linktr.ee",
    "tiktok.com",
    "youtube.com",
    "google.com",
    "goo.gl",
    "g.page",
    "ameblo.jp",
    "areamarker.com",
    "favy.jp",
    "yelp.com",
    "tripadvisor.com",
    "tripadvisor.jp",
    "jalan.net",
    "rakuten.co.jp",
    "ubereats.com",
    "demae-can.com",
    # 終了した載せ先のサービス。サービスごと消えているので、店の生死を表さない
    "gourmet.yahoo.co.jp",
    "blogs.yahoo.co.jp",
    "loco.yahoo.co.jp",
    "blog.goo.ne.jp",
    "nifty.com",
    "ggyao.usen.com",
    "gourmet.livedoor.com",
    "gnavi.joy.ne.jp",
    "mypl.net",
    "locoplace.jp",
)

# 2 階層目まで登録できるドメイン（example.co.jp の co.jp）
SECOND_LEVEL = {"co", "or", "ne", "ac", "go", "lg", "ed", "gr", "ad", "com", "net", "org"}


def registrable(host: str) -> str:
    labels = host.lower().rstrip(".").split(".")
    if len(labels) >= 3 and labels[-2] in SECOND_LEVEL:
        return ".".join(labels[-3:])
    return ".".join(labels[-2:])


def is_skipped(host: str) -> bool:
    host = host.lower()
    return any(host == h or host.endswith("." + h) for h in SKIPPED_HOSTS)


def fetch(url: str, method: str):
    request = Request(url, method=method, headers={"User-Agent": USER_AGENT, "Accept": "text/html,*/*"})
    context = ssl.create_default_context()
    with urlopen(request, timeout=TIMEOUT, context=context) as response:
        if method == "GET":
            response.read(1024)
        return response.status, response.geturl()


def resolves(host: str) -> bool:
    try:
        socket.getaddrinfo(host, None)
        return True
    except socket.gaierror:
        return False


def check(url: str) -> dict:
    host = urlsplit(url).hostname or ""
    row = {"url": url, "checked_at": datetime.now(UTC).isoformat(timespec="seconds")}
    if not host:
        return row | {"status": "error", "error": "no host"}
    if is_skipped(host):
        return row | {"status": "skipped"}
    if not resolves(host):
        # 頭に www の無いドメインは、www を付けた名前だけが引けることがある
        if not host.startswith("www.") and resolves("www." + host):
            url = url.replace(f"//{host}", f"//www.{host}", 1)
        else:
            return row | {"status": "not_found", "error": "dns: name does not resolve"}
    last_error = None
    # HEAD に 404 や 405 を返すサーバーがあるので、HEAD で通らなければ GET の結果で決める
    for method in ("HEAD", "GET"):
        try:
            code, final = fetch(url, method)
        except HTTPError as exc:
            last_error = {"http_status": exc.code, "final_url": exc.geturl(), "error": f"HTTP {exc.code}"}
            continue
        except URLError as exc:
            last_error = {"error": str(exc.reason)[:200]}
            continue
        except Exception as exc:  # 壊れたリダイレクト先（InvalidURL など）も、その URL の error として残す
            last_error = {"error": f"{type(exc).__name__}: {str(exc)[:200]}"}
            continue
        final_host = urlsplit(final).hostname or ""
        status = "ok" if registrable(final_host) == registrable(host) else "domain_changed"
        return row | {"status": status, "http_status": code, "final_url": final}
    if last_error and last_error.get("http_status") in (404, 410):
        return row | {"status": "not_found", **last_error}
    return row | {"status": "error", **(last_error or {})}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("database")
    parser.add_argument("--max-age-days", type=int, default=30)
    parser.add_argument("--workers", type=int, default=8)
    parser.add_argument("--cities", nargs="*", default=[], help="確かめる区市町村（5 桁）。unverified の候補も確かめる")
    args = parser.parse_args()

    fresh_after = datetime.now(UTC) - timedelta(days=args.max_age_days)
    done = set()
    if OUTPUT.exists():
        for line in OUTPUT.open():
            r = json.loads(line)
            # 載せ先に足したホストの URL は、前の結果を捨てて skipped にし直す
            if r["status"] != "skipped" and is_skipped(urlsplit(r["url"]).hostname or ""):
                continue
            if datetime.fromisoformat(r["checked_at"]) >= fresh_after:
                done.add(r["url"])

    con = duckdb.connect(args.database, read_only=True)
    urls = [
        r[0]
        for r in con.sql(
            """
            select distinct unnest(string_split(websites, ' ')) as url
            from (
                select websites from places.place
                where status = 'confirmed' and websites is not null
                  and (len($cities) = 0 or list_contains($cities, city_code))
                union all
                select o.websites
                from places.int_overture_store as s
                join places.raw_overture as o on o.id = s.overture_id
                where s.pre_exclude_reason is null and o.websites is not null
                  and list_contains($cities, s.city_code)
                  and s.overture_id not in (select overture_id from places.int_registry_overture)
            )
            order by url
            """,
            params={"cities": args.cities},
        ).fetchall()
    ]
    # 同じホストの URL が並ぶと、空いた枠がそのホストの順番待ちで埋まるので、混ぜてから叩く
    todo = sorted((u for u in urls if u not in done), key=lambda u: hashlib.md5(u.encode()).hexdigest())
    print(f"urls: {len(urls)}, fresh: {len(urls) - len(todo)}, to check: {len(todo)}", file=sys.stderr)

    lock = threading.Lock()
    host_locks: dict[str, threading.Lock] = {}
    host_last: dict[str, float] = {}
    counts: dict[str, int] = {}

    def run(url: str) -> None:
        host = registrable(urlsplit(url).hostname or "")
        with lock:
            host_lock = host_locks.setdefault(host, threading.Lock())
        with host_lock:
            wait = host_last.get(host, 0) + 1 - time.monotonic()
            if wait > 0 and not is_skipped(urlsplit(url).hostname or ""):
                time.sleep(wait)
            row = check(url)
            host_last[host] = time.monotonic()
        with lock:
            with OUTPUT.open("a") as f:
                f.write(json.dumps(row, ensure_ascii=False) + "\n")
            counts[row["status"]] = counts.get(row["status"], 0) + 1
            total = sum(counts.values())
            if total % 1000 == 0:
                print(f"checked {total}: {counts}", file=sys.stderr)

    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        list(pool.map(run, todo))
    print(json.dumps(counts))


if __name__ == "__main__":
    main()
