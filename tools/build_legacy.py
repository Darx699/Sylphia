"""Process Sylphia's download spool, then pack a portable x64 verification archive."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import time

root = Path(__file__).resolve().parents[1]
cache = root / ".cache/legacy"
catalogue = json.loads((root / "src/catalog_mapdb.json").read_text(encoding="utf-8"))


def process(follow):
    with subprocess.Popen([root / ".cache/index_legacy.exe"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, text=True, cwd=root) as child:
        while True:
            for file in cache.glob("*.sspm"):
                if not file.stem.isdigit() or file.is_symlink():
                    continue
                child.stdin.write(file.stem + "\n")
                child.stdin.flush()
                if child.stdout.readline().strip() not in ("valid", "invalid"):
                    raise RuntimeError("indexer stopped")
                # Only discard our temporary downloads, never the player's library.
                file.unlink()
            if not follow or ((cache / "finished").exists() and not any(cache.glob("*.sspm"))):
                break
            time.sleep(1)
        child.stdin.close()


def pack():
    hashes = {}
    revisions = {}
    report = []
    with (cache / "legacy074.dat").open("wb") as target:
        for i, row in enumerate(catalogue):
            file = cache / f"{i}.bin"
            if not file.exists():
                reject = file.with_suffix(".reject")
                report.append((row["id"], reject.read_text() if reject.exists() else "unavailable"))
                continue
            data = file.read_bytes()
            info = json.loads(data.split(b"\n", 1)[0])
            if hashlib.sha256(data.split(b"\n", 1)[1]).hexdigest() != info["digest"]:
                raise ValueError(f"Corrupt note data in {file}")
            if info["fp"] in hashes:
                report.append((row["id"], "same file"))
                continue
            hashes[info["fp"]] = "-" if row["broken"] else row["id"]
            revisions.setdefault(info["digest"], set()).add(info["fp"])
            target.write(data)
    if not hashes:
        raise RuntimeError("No verified revisions available")
    (root / "src/legacy_hashes.txt").write_bytes(
        "".join(h+" "+hashes[h]+"\n" for h in sorted(hashes)).encode())
    # Never choose between multiple approved revisions of identical gameplay.
    (root / "src/legacy_notes.txt").write_bytes(
        "".join(f"{digest} {next(iter(fps))}\n" for digest, fps in sorted(revisions.items())
                if len(fps) == 1).encode())
    (cache / "exceptions.json").write_text(json.dumps(report,indent=2))
    print("Validated unique revisions", len(hashes), "exceptions",len(report))


if __name__ == "__main__":
    process("--follow" in sys.argv)
    pack()
