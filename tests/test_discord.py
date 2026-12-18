"""Exercise the actual Nim + Bloom flow offline with a mock Discord HTTPS provider."""
import base64
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time
from urllib.parse import parse_qs, urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "deploy" / "bloom"))
import main as bloom


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def run(binary, root):
    device, other = (secrets.token_hex(32) for i in range(2))
    uid = "123456789012345678"
    challenge = ""

    def fake(method, path, headers, body=None):
        if method == "POST":
            q = parse_qs(body)
            assert path == "/api/oauth2/token"
            assert q["client_id"] == [bloom.CLIENT_ID] and q["redirect_uri"] == [bloom.CALLBACK]
            assert q["code"] == ["fixture"]
            proof = hashlib.sha256(q["code_verifier"][0].encode()).digest()
            assert base64.urlsafe_b64encode(proof).decode().rstrip("=") == challenge
            return dict(access_token="fake-token", token_type="Bearer", scope="identify")
        assert headers["Authorization"] == "Bearer fake-token" and path == "/api/v10/users/@me"
        return dict(id=uid, username="verified")

    bloom.discord_request = fake
    (root / "maps").mkdir()
    (root / "approved.txt").touch()
    players = root / "players.txt"
    players.write_text(digest(device))
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]

    def request(path, cookie="", data=None):
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        try:
            conn.request("GET" if data is None else "POST", path, data, {"Cookie": cookie})
            res = conn.getresponse()
            return res.status, res.headers, res.read().decode()
        finally:
            conn.close()

    def post(key, op="browse", tail=b"", **fields):
        data = dict(key=key, v="sylphia-16-v2", op=op, name="untrusted", **fields)
        return json.loads(request("/v2", data=json.dumps(data).encode()+b"\n"+tail)[2])

    def login(key, remember=False):
        nonlocal challenge
        proof = secrets.token_hex(32)
        status, headers, _ = request("/auth/discord/start?challenge=" + digest(proof))
        assert status == 302 and "HttpOnly" in headers["Set-Cookie"]
        url = urlsplit(headers["Location"])
        assert url.netloc == "discord.com"
        params = parse_qs(url.query)
        assert params["scope"] == ["identify"] and params["code_challenge_method"] == ["S256"]
        assert params["redirect_uri"] == [bloom.CALLBACK]
        challenge = params["code_challenge"][0]
        callback = "/auth/discord/callback?state=" + params["state"][0] + "&code=fixture"
        cookie = headers["Set-Cookie"].split(";")[0]
        assert request(callback)[0] == 400
        assert request(callback+"&state=bad", cookie)[0] == 400
        status, _, html = request(callback, cookie)
        assert status == 200 and "fake-token" not in html, html
        assert request(callback, cookie)[0] == 400
        pin = re.search(r"<code>([0-9a-f]{12})</code>", html)[1]
        assert "error" in post(key, "discordLogin", pin=pin, proof="0"*64)
        reply = post(key, "discordLogin", pin=pin, proof=proof, remember=remember)
        assert "error" in post(key, "discordLogin", pin=pin, proof=proof)
        assert reply["name"] == ("Test Player" if phase >= 4 else "verified") and "fake-token" not in str(reply)
        return reply

    with bloom.adapter() as adapter:
        env = dict(os.environ, SYLPHIA_DATA=str(root), SERVER_PORT=str(port),
                   SYLPHIA_ALLOW_EMPTY="1", SYLPHIA_BIND="127.0.0.1",
                   SYLPHIA_DISCORD_PORT=str(adapter.server_address[1]),
                   SYLPHIA_DISCORD_SECRET=adapter.secret)
        for phase in range(6 if len(sys.argv) > 2 else 5):
            saved = root / "discord-sessions" / (digest(other)+".json")
            if phase == 2:
                # The previous login expired while the server was offline.
                record = json.loads(saved.read_text())
                record["expires"] = int(time.time()) - 1
                saved.write_text(json.dumps(record))
            if phase == 3:
                # Exercise a signed-in player who has never been on the allowlist.
                uid = "323456789012345678"
                env["SYLPHIA_SIGNIN_ONLY"] = "1"
                fp = digest("test-legacy")
                notes = b"".join(struct.pack("<ddq",1,1,t) for t in (100000,200000,300000))
                header = dict(fp=fp,title="Fixture",notes=3,duration=300000,
                              digest=hashlib.sha256(notes).hexdigest())
                (root/"legacy074.dat").write_bytes(json.dumps(header).encode()+b"\n"+notes)
                avatar = base64.b64encode(bytes([171])*8192)
            if phase == 5:
                shutil.copyfile(sys.argv[2], root/"legacy074.dat")
            service = subprocess.Popen([binary], env=env)
            try:
                for _ in range(60):
                    try:
                        assert request("/healthz")[0] == 200
                        break
                    except ConnectionRefusedError:
                        time.sleep(.05)
                if phase == 0:
                    assert "Session expired" in post(device, session="bad")["error"]
                    account = login(other)
                    assert not account["approved"] and not account["canLink"]
                    assert "error" in post(other, "discordLink", session=account["session"])
                    user = login(device)
                    token = user["session"]
                    assert user["canLink"] and user["id"] == digest("discord:"+uid)
                    assert "Not approved" in post(device, session=token)["error"]
                    assert "Session expired" in post(other, session=token)["error"]
                    linked = post(device, "discordLink", session=token)
                    assert linked["id"] == digest(device) and linked["approved"]
                    assert "error" in post(device, "discordLink", session=token)
                    assert post(device, "discordLogout", session=token)["signedOut"]
                    assert "Session expired" in post(device, session=token)["error"]
                    uid = "223456789012345678"
                    assert not login(device)["canLink"]
                    uid = "123456789012345678"
                elif phase < 3:
                    if phase == 1:
                        assert "Session expired" in post(other,"discordResume",session=account["session"])["error"]
                    else:
                        assert "Session expired" in post(other,"discordResume",session=user["session"])["error"]
                        assert not saved.exists()
                    user = login(other,remember=True)
                    assert user["linked"] and user["id"] == digest(device)
                    assert user["approved"] == (phase == 1)
                    error = post(other, session=user["session"])["error"]
                    assert ("No ranked maps" if phase == 1 else "Not approved") in error
                    players.write_text("")
                else:
                    assert "Sign in" in post(device)["error"]
                    assert "Sign in" in post(other, "create", fp=fp)["error"]
                    if phase == 4:
                        assert "Session expired" in post(device,"discordResume",session=token)["error"]
                        player = post(other,"discordResume",session=token)
                        assert player["session"] == token
                    else:
                        if phase == 5:
                            assert "Session expired" in post(other,"discordResume",session=token)["error"]
                        player = login(other,remember=True)
                    assert player["approved"] and not player["canLink"]
                    token = player["session"]
                    def send(op, **fields):
                        return post(other, op, session=token, **fields)
                    if phase == 5:
                        files = (Path(__file__).resolve().parents[1]/"src/legacy_hashes.txt").read_text().splitlines()
                        expected = {row.split()[0] for row in files}
                        maps = send("browse")["maps"]
                        assert {item["fp"] for item in maps} == expected
                        assert not any(item["download"] for item in maps)
                        assert "maps" not in send("rooms")
                        assert send("solo",fp=maps[-1]["fp"])["ticket"]
                        print("PASS authenticated legacy catalogue",len(maps),"revisions")
                        continue
                    fixture, = send("browse")["maps"]
                    assert fixture["fp"] == fp and fixture["title"] == "Fixture" and not fixture["download"]
                    assert fixture["basePP"] >= 1 and fixture["seconds"] == 0
                    if phase == 4:
                        assert player["name"] == "Test Player" and player["avatar"] == avatar.decode()
                        assert send("browse")["profile"]["pp"] > 0
                        assert send("setAvatar")["avatar"] == ""
                        assert send("discordLogout")["signedOut"]
                        assert not saved.exists()
                        assert "Session expired" in send("discordResume")["error"]
                        print("PASS remembered sessions, device binding, expiry, logout and profile recovery")
                        continue
                    entry = json.loads(saved.read_text())
                    assert entry["digest"] == digest(token)
                    assert token not in saved.read_text() and other not in saved.read_text()
                    assert abs(entry["expires"]-time.time()-30*86400) < 10
                    assert "error" in send("setAvatar",tail=b"garbage")
                    assert send("setAvatar",tail=avatar)["avatar"] == avatar.decode()
                    assert "error" in send("download",fp=fp)
                    assert "error" in send("solo",fp=digest("forged"))
                    run_info = send("solo",fp=fp)
                    assert run_info["live"] and run_info["private"] and not send("rooms")["rooms"]
                    assert run_info["players"][0]["avatar"] == avatar.decode()
                    time.sleep(run_info["leftMs"]/1000+0.32)
                    trace = b"".join(struct.pack("<iii",5000000+t,1000000,1000000)
                                     for t in range(0,300001,50000))
                    result = send("submit",fp=fp,code=run_info["code"],revision=1,
                                  ticket=run_info["ticket"],tail=trace)
                    assert result["done"] and result["pp"] > 0 and result["score"] == 150
                    assert send("leave",code=run_info["code"])["left"]
                    assert "error" in send("setName",display=" "*5)
                    assert send("setName",display="Test Player")["name"] == "Test Player"
                    assert send("browse",fp=fp)["board"][0]["name"] == "Test Player"
                    assert send("rooms")["leaders"][0]["name"] == "Test Player"
                    room = send("create",fp=fp)
                    assert room["players"][0]["name"] == "Test Player"
                    assert send("leave",code=room["code"])["left"]
                    assert send("rooms")["rooms"][0]["size"] == 0
                    assert send("join",code=room["code"],fp=fp)["owner"]
                    print("PASS sign-in required, open access, profiles, ranked solo, empty rooms")
            finally:
                service.terminate()
                service.wait(timeout=5)
    assert json.loads((root / "discord-links.json").read_text()) == {digest("discord:123456789012345678"):digest(device)}
    print("PASS browser proof, PKCE, one-use code, device binding, link, sign-out, restart and revocation")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        run(Path(sys.argv[1]).resolve(), Path(tmp))
