"""Run the SQL cursor test against an isolated local TLS LetoDBf server."""
import argparse
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("server", type=Path)
parser.add_argument("client", type=Path)
parser.add_argument("--timeout", type=int, default=45, help="Client timeout in seconds")
args = parser.parse_args()
if args.timeout < 1:
    parser.error("--timeout must be positive")
server, client = args.server.resolve(), args.client.resolve()

with tempfile.TemporaryDirectory(prefix="leto-sqlcursor-") as directory:
    root = Path(directory)
    exe = root / "letodb"
    shutil.copy2(server, exe)
    (root / "data").mkdir()
    subprocess.run([
        "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
        "-keyout", str(root / "key.pem"), "-out", str(root / "ca.pem"),
        "-days", "1", "-subj", "/CN=localhost",
        "-addext", "subjectAltName=IP:127.0.0.1"
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    if port < 20000 or port > 65534:
        raise SystemExit("Choose an ephemeral port in the range 20000–65534")
    (root / "letodb.ini").write_text(
        f"[MAIN]\nIP=127.0.0.1\nPort={port}\nDataPath={root / 'data'}\n"
        "Default_Driver=CDX\nShare_Tables=0\nNo_Save_WA=1\nDebug=0\nPass_for_Login=0\n"
    )
    env = os.environ.copy()
    env.pop("LETO_TRANSPORT", None)
    env.update(LETO_TLS_CERT=str(root / "ca.pem"), LETO_TLS_KEY=str(root / "key.pem"),
               LETO_TLS_CA=str(root / "ca.pem"))
    try:
        subprocess.run([str(exe)], cwd=root, env=env, check=True, timeout=15,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(0.5)
        subprocess.run([str(client), str(port), "--disposable"], cwd=root,
                       env=env, check=True, timeout=args.timeout)
    finally:
        subprocess.run([str(exe), "stop"], cwd=root, env=env, timeout=10,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(0.3)
