"""Download official SSPMs into a bounded spool for the offline ranked verifier."""
from concurrent.futures import ThreadPoolExecutor
import http.client
import json
from pathlib import Path
import re
import shutil
import threading
import time
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / ".cache" / "legacy"
THREAD = threading.local()
LIMIT = 128 * 1024 * 1024


def fetch(item):
    index, entry = item
    url = urlsplit(entry["download"])
    if (url.scheme != "https" or url.netloc != "cdn.rhythia.net" or url.query or url.fragment or
            not re.fullmatch(r"/maps/[a-z0-9_-]+\.sspm", url.path)):
        return index, "bad-url"
    stem = CACHE / str(index)
    if any(stem.with_suffix(ext).exists() for ext in (".sspm", ".bin", ".reject")):
        return index, "cached"
    # Start build_legacy.py alongside this tool to release space as files arrive.
    while len(list(CACHE.glob("*.sspm"))) > 768:
        time.sleep(1)
    if shutil.disk_usage(CACHE).free < 2 * 1024**3:
        raise IOError("Insufficient free space")
    for attempt in range(3):
        try:
            if not getattr(THREAD, "connection", None):
                THREAD.connection = http.client.HTTPSConnection("cdn.rhythia.net", timeout=30)
            conn = THREAD.connection
            conn.request("GET", url.path, headers={"User-Agent": "Sylphia/0.7 catalogue verifier"})
            r = conn.getresponse()
            if r.status == 404:
                conn.close()
                return index, "missing"
            if r.status == 429:
                conn.close()
                time.sleep(min(120, int(r.getheader("Retry-After", "30"))))
                continue
            if r.status != 200 or r.length is None or not 1 <= r.length <= LIMIT:
                raise ValueError(f"status={r.status} length={r.length}")
            length = r.length
            data = r.read()
            if len(data) != length or not data.startswith(b"SS+m"):
                return index, "invalid"
            temp = stem.with_suffix(".part")
            temp.write_bytes(data)
            temp.replace(stem.with_suffix(".sspm"))
            return index, length
        except (OSError, ValueError, http.client.HTTPException) as exc:
            last = str(exc)
            if getattr(THREAD, "connection", None):
                THREAD.connection.close()
            time.sleep(1 + 2 * attempt)
    return index, locals().get("last", "rate limited")


def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    (CACHE / "finished").unlink(missing_ok=True)
    data = json.loads((ROOT / "src/catalog_mapdb.json").read_text(encoding="utf-8"))
    order = sorted(enumerate(data), key=lambda x: x[1]["broken"])
    with ThreadPoolExecutor(max_workers=8) as pool, (CACHE / "fetch.log").open("a") as log:
        for index, result in pool.map(fetch, order):
            print(index, result, file=log, flush=True)
    (CACHE / "finished").touch()


if __name__ == "__main__":
    main()
