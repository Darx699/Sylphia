"""Run with python tests/test_lobby.py path/to/compiled/lobbyserver."""
import hashlib
import http.client
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time
import wave


def run(binary, root):
    maps = root / "maps"
    maps.mkdir()
    (maps / "check.txt").write_text("fixture,1|1|100,1|1|200,1|1|300", encoding="ascii")
    with wave.open(str(maps / "check.wav"), "wb") as audio:
        audio.setparams((1, 2, 8000, 0, "NONE", "NONE"))
        audio.writeframes(bytes(8000))
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    env = dict(os.environ, SYLPHIA_DATA=str(root), SERVER_PORT=str(port), SYLPHIA_BIND="127.0.0.1")
    listed = subprocess.check_output([binary, "--list"], env=env)
    fp = listed.split()[0].decode("ascii")
    assert len(fp) == 64
    (root / "approved.txt").write_bytes(listed)
    shutil.copyfile(maps / "check.wav", maps / "other.wav")
    (maps / "other.txt").write_text("another,1|1|100,1|1|200,1|1|300", encoding="ascii")
    listed = subprocess.check_output([binary, "--list"], env=env)
    fp2, = [line.split()[0].decode("ascii") for line in listed.splitlines()
            if line.split()[0].decode("ascii") != fp]
    (root / "approved.txt").write_bytes(listed)
    (root / "share.txt").write_text(fp, encoding="ascii")
    keys = [secrets.token_hex(32) for _ in range(2)]
    code = ""
    revision = 1

    def post(index, op, trace=b"", **more):
        header = dict(v="sylphia-16-v2", name=f"Player{index}", key=keys[index],
                      op=op, fp=fp, code=code, revision=revision)
        header.update(more)
        body = json.dumps(header).encode("ascii") + b"\n" + trace
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=4)
        try:
            conn.request("POST", "/v2", body)
            response = conn.getresponse()
            assert response.status == 200
            reply = response.read()
            if reply.startswith(b"SYLMAP2\n"):
                return reply[8:]
            return json.loads(reply)
        finally:
            conn.close()

    service = subprocess.Popen([binary], env=env)
    try:
        for i in range(60):
            try:
                assert {m["fp"] for m in post(0, "browse")["maps"]} == {fp, fp2}
                break
            except ConnectionRefusedError:
                time.sleep(0.05)
        assert post(0, "download").endswith((maps / "check.wav").read_bytes())
        assert "error" in post(0, "download", fp=fp2)
        assert "error" in post(0, "download", fp="0" * 64)
        mods = ("hitw_us:55000;hbox:1.14;speed:1.25;speedwin:1;hr:1;energy:0;"
                "noregen:0;nofail:0;sd:0;legacy:0;mx:1;my:0;scoring:3")
        for bad in (mods.replace("1.14","2.0"),mods.replace("55000","80000"),mods+";sd:1"):
            assert "error" in post(0,"solo",rules=bad)
        code = post(0,"create",rules=mods)["code"]
        assert "error" in post(1,"join")
        assert post(1,"join",rules=mods)["rules"] == mods
        assert "error" in post(1,"ready")
        assert post(1,"ready",rules=mods)["ready"]
        assert post(1,"leave")["left"] and post(0,"leave")["left"]
        code = post(0, "create", private=True)["code"]
        assert not any(room["code"] == code for room in post(1, "browse")["rooms"])
        assert post(0, "browse")["membership"] == {"code": code, "fp": fp}
        assert "membership" not in post(1, "browse")
        assert "error" in post(1, "join", fp="0" * 64)
        assert len(post(1, "join", fp="")["players"]) == 2
        assert post(1, "ready")["ready"]
        assert "error" in post(1, "select", next=fp2)
        revision = post(0, "select", next=fp2)["revision"]
        assert post(1, "poll")["fp"] == fp2
        assert not post(1, "poll")["ready"]
        revision = post(0, "select", next=fp, fp=fp2)["revision"]
        assert "error" in post(1, "ready", revision=1)
        assert "error" in post(0, "start")
        assert post(0, "ready")["ready"]
        assert post(1, "ready")["ready"]
        host = post(0, "start")
        guest = post(1, "poll")
        assert post(1,"poll",playing=True) == {"code":code,"revision":revision,"alive":True}
        assert guest["live"] and guest["ticket"] != host["ticket"]
        time.sleep(host["leftMs"] / 1000 + 0.32)
        trace = b"".join(struct.pack("<iii", 5000000 + t, 1000000, 1000000)
                         for t in range(0, 300001, 50000))
        assert "error" in post(1, "submit", trace, ticket=host["ticket"])
        accepted = post(0, "submit", trace, ticket=host["ticket"], score=999999)
        assert accepted["done"] and accepted["score"] == 150 and accepted["pp"] > 0
        assert accepted["profile"] == {"pp":accepted["pp"], "place":1, "maps":1}
        assert accepted["gain"] == accepted["pp"]
        assert post(1,"browse")["leaders"][0]["name"] == "Player0"
        assert "error" in post(0, "submit", trace, ticket=host["ticket"])
        assert "error" in post(1, "submit", trace, ticket=guest["ticket"])
        assert post(1, "poll")["board"][0]["score"] == 150
        assert post(0, "return")["returned"]
        reset = post(1, "return")
        revision = reset["revision"]
        assert not reset["live"] and not any(p["ready"] for p in reset["players"])
        assert "error" in post(0, "submit", trace, ticket=host["ticket"])
        assert post(0, "ready")["ready"]
        assert post(1, "ready")["ready"]
        again = post(0, "start")
        time.sleep(again["leftMs"] / 1000 + 0.32)
        changed = trace[:-4] + struct.pack("<i", 1000001)
        assert post(0, "submit", changed, ticket=again["ticket"])["done"]
        assert post(0, "leave")["left"]
        remaining = post(1, "poll")
        assert remaining["owner"] and remaining["players"][1]["departed"]
        assert remaining["players"][1]["score"] == 150
        assert len(post(1, "return")["players"]) == 1
        assert "membership" not in post(0, "browse")
        assert post(1, "leave")["left"]
        print("PASS private join, sharing policy, map rotation, readiness, ticket isolation, PP, rematch and host transfer")
    finally:
        service.terminate()
        service.wait(timeout=5)

    # Simulate the upgrade with an inflated v1 best. Preserve its exact bytes.
    board_file = root/"scores"/(fp+".json")
    previous = json.loads(board_file.read_text())
    for row in previous:
        assert row.pop("ppVersion") == 2
        row.pop("rules")
        row["pp"] = 792
    before = json.dumps(previous).encode()
    board_file.write_bytes(before)
    (root / "players.txt").write_text(hashlib.sha256(keys[0].encode("ascii")).hexdigest(), encoding="ascii")
    env["SYLPHIA_ALLOW_EMPTY"] = "1"
    for approved, expected in [(listed, accepted["pp"]), (fp2.encode(), 0), (b"", None)]:
        (root / "approved.txt").write_bytes(approved)
        (root / "share.txt").write_bytes(b"")
        service = subprocess.Popen([binary], env=env)
        try:
            for _ in range(60):
                try:
                    reply = post(0, "browse")
                    if expected is None:
                        assert "No ranked maps" in reply["error"]
                        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=3)
                        conn.request("GET", "/healthz")
                        health = json.loads(conn.getresponse().read())
                        conn.close()
                        assert health == {"protocol":"sylphia-16-v2","maps":0,"restricted":True,"ppVersion":2,"rankedMods":True}
                    else:
                        assert reply["profile"]["pp"] == expected
                        assert (root/"scores-before-pp2"/board_file.name).read_bytes() == before
                        converted = json.loads(board_file.read_text())
                        assert converted[0]["ppVersion"] == 2 and converted[0]["pp"] == accepted["pp"]
                        assert converted[0]["trace"] == previous[0]["trace"]
                    assert "Not approved" in post(1, "browse")["error"]
                    assert "Not approved" in post(1, "download")["error"]
                    break
                except ConnectionRefusedError:
                    time.sleep(0.05)
            else:
                raise RuntimeError("Lobby did not restart")
        finally:
            service.terminate()
            service.wait(timeout=5)
    print("PASS standings persist and ignore revoked approvals")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        run(str(Path(sys.argv[1]).resolve()), Path(folder))
