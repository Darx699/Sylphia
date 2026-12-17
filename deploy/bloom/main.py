"""Launch the native lobby on the port allocated by DuckPanel."""
import hmac
import http.client
import json
import os
import re
import secrets
import signal
import socketserver
import subprocess
import threading
from contextlib import contextmanager
from pathlib import Path
from urllib.parse import urlencode

CLIENT_ID = "1346947564112707614"
CALLBACK = "https://sylphia.blockworlds.io/auth/discord/callback"


def discord_request(method, path, headers, body=None):
    conn = http.client.HTTPSConnection("discord.com", timeout=5)
    try:
        conn.request(method, path, body=body, headers=headers)
        response = conn.getresponse()
        if response.status != 200:
            raise ValueError("Discord unavailable")
        return json.loads(response.read(65536))
    finally:
        conn.close()


def identify(code, verifier):
    grant = discord_request("POST", "/api/oauth2/token",
                            {"Content-Type": "application/x-www-form-urlencoded"},
                            urlencode(dict(grant_type="authorization_code", client_id=CLIENT_ID,
                                           code=code, code_verifier=verifier, redirect_uri=CALLBACK)))
    if "identify" not in grant["scope"].split() or grant["token_type"].lower() != "bearer":
        raise ValueError("Missing permission")
    user = discord_request("GET", "/api/v10/users/@me",
                           {"Authorization": "Bearer " + grant["access_token"]})
    if not re.fullmatch(r"[1-9][0-9]{5,19}", user["id"]) or user.get("bot"):
        raise ValueError("Invalid user")
    return {"uid": user["id"], "name": user["username"]}


class Exchange(socketserver.StreamRequestHandler):
    """Local TLS adapter for the static Nim binary. Never log codes or return grants."""
    timeout = 12

    def handle(self):
        try:
            msg = json.loads(self.rfile.readline(2048))
            if not hmac.compare_digest(msg["secret"], self.server.secret):
                return
            result = identify(msg["code"], msg["verifier"])
            self.wfile.write(json.dumps(result).encode() + b"\n")
        except Exception:
            # A closed socket tells the lobby to discard this attempt.
            return


@contextmanager
def adapter():
    server = socketserver.ThreadingTCPServer(("127.0.0.1", 0), Exchange)
    server.daemon_threads = True
    server.secret = secrets.token_hex(32)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        yield server
    finally:
        server.shutdown()
        server.server_close()


def main():
    root = Path(__file__).resolve().parent
    binary = root / "SylphiaLobby"
    if not binary.is_file() or binary.is_symlink():
        raise SystemExit("Missing Linux lobby executable")
    port = int(os.environ["SERVER_PORT"])
    if not 1 <= port <= 65535:
        raise SystemExit("Invalid allocation")
    os.umask(0o077)
    for folder in ("maps", "scores"):
        (root / folder).mkdir(exist_ok=True)
    for name in ("approved.txt", "share.txt", "players.txt"):
        path = root / name
        if not path.exists():
            path.touch(exist_ok=False)
        if path.is_symlink() or not path.is_file():
            raise SystemExit("Invalid configuration file " + name)
    binary.chmod(0o700)
    env = dict(SYLPHIA_DATA=str(root), SYLPHIA_BIND="0.0.0.0",
               SYLPHIA_ALLOW_EMPTY="1", SYLPHIA_SIGNIN_ONLY="1", SERVER_PORT=str(port))
    with adapter() as server:
        env.update(SYLPHIA_DISCORD_PORT=str(server.server_address[1]),
                   SYLPHIA_DISCORD_SECRET=server.secret)
        with subprocess.Popen([str(binary)], env=env) as child:
            def stop(*_):
                child.terminate()
            signal.signal(signal.SIGTERM, stop)
            signal.signal(signal.SIGINT, stop)
            raise SystemExit(child.wait())


if __name__ == "__main__":
    main()
