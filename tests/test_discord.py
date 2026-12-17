"""Exercise the actual Nim + Bloom flow offline with a mock Discord HTTPS provider."""
import base64
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import secrets
import socket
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

    def post(key, op="browse", **fields):
        data = dict(key=key, v="sylphia-16-v2", op=op, name="untrusted", **fields)
        return json.loads(request("/v2", data=json.dumps(data)+"\n")[2])

    def login(key):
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
        reply = post(key, "discordLogin", pin=pin, proof=proof)
        assert "error" in post(key, "discordLogin", pin=pin, proof=proof)
        assert reply["name"] == "verified" and "fake-token" not in str(reply)
        return reply

    with bloom.adapter() as adapter:
        env = dict(os.environ, SYLPHIA_DATA=str(root), SERVER_PORT=str(port),
                   SYLPHIA_ALLOW_EMPTY="1", SYLPHIA_BIND="127.0.0.1",
                   SYLPHIA_DISCORD_PORT=str(adapter.server_address[1]),
                   SYLPHIA_DISCORD_SECRET=adapter.secret)
        for phase in range(3):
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
                else:
                    user = login(other)
                    assert user["linked"] and user["id"] == digest(device)
                    assert user["approved"] == (phase == 1)
                    error = post(other, session=user["session"])["error"]
                    assert ("No ranked maps" if phase == 1 else "Not approved") in error
                    players.write_text("")
            finally:
                service.terminate()
                service.wait(timeout=5)
    assert json.loads((root / "discord-links.json").read_text()) == {digest("discord:"+uid):digest(device)}
    print("PASS browser proof, PKCE, one-use code, device binding, link, sign-out, restart and revocation")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        run(Path(sys.argv[1]).resolve(), Path(tmp))
