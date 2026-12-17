"""Launch the native lobby on the port allocated by DuckPanel."""
import os
from pathlib import Path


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
               SYLPHIA_ALLOW_EMPTY="1", SERVER_PORT=str(port))
    os.execve(binary, [str(binary)], env)


if __name__ == "__main__":
    main()
