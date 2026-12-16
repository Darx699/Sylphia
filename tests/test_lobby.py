"""Run with python tests/test_lobby.py path/to/compiled/lobbyserver."""
import http.client
import json
import os
from pathlib import Path
import secrets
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
    keys = [secrets.token_hex(32) for _ in range(2)]
    code = ""

    def post(index, op, trace=b"", **more):
        header = dict(v="sylphia-16-v1", name=f"Player{index}", key=keys[index],
                      op=op, fp=fp, code=code)
        header.update(more)
        body = json.dumps(header).encode("ascii") + b"\n" + trace
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=4)
        try:
            conn.request("POST", "/v1", body)
            response = conn.getresponse()
            assert response.status == 200
            return json.loads(response.read())
        finally:
            conn.close()

    service = subprocess.Popen([binary], env=env)
    try:
        for i in range(60):
            try:
                assert post(0, "browse")["maps"][0]["fp"] == fp
                break
            except ConnectionRefusedError:
                time.sleep(0.05)
        code = post(0, "create")["code"]
        assert post(0, "browse")["membership"] == {"code": code, "fp": fp}
        assert "membership" not in post(1, "browse")
        assert "error" in post(1, "join", fp="0" * 64)
        assert len(post(1, "join")["players"]) == 2
        assert "error" in post(0, "start")
        assert post(0, "ready")["ready"]
        assert post(1, "ready")["ready"]
        host = post(0, "start")
        guest = post(1, "poll")
        assert guest["live"] and guest["ticket"] != host["ticket"]
        time.sleep(host["leftMs"] / 1000 + 0.32)
        trace = b"".join(struct.pack("<iii", 5000000 + t, 1000000, 1000000)
                         for t in range(0, 300001, 50000))
        assert "error" in post(1, "submit", trace, ticket=host["ticket"])
        accepted = post(0, "submit", trace, ticket=host["ticket"], score=999999)
        assert accepted["done"] and accepted["score"] == 150 and accepted["pp"] > 0
        assert "error" in post(0, "submit", trace, ticket=host["ticket"])
        assert "error" in post(1, "submit", trace, ticket=guest["ticket"])
        assert post(1, "poll")["board"][0]["score"] == 150
        assert post(0, "leave")["left"]
        assert "membership" not in post(0, "browse")
        assert post(1, "leave")["left"]
        print("PASS two players, approved hash, readiness, replay verification, PP and duplicate rejection")
    finally:
        service.terminate()
        service.wait(timeout=5)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        run(str(Path(sys.argv[1]).resolve()), Path(folder))
