"""Linux acceptance test for crash recovery. Currently expected to fail.

Build rddleto.hbp first. Uses only a temporary DataPath and server.
"""
import os
from pathlib import Path
import signal
import socket
import subprocess
import tempfile
import time

from run_transaction_undo import ROOT, server_pids


def main():
    with tempfile.TemporaryDirectory(prefix="letodb-crash-") as temporary:
        directory = Path(temporary).resolve()
        for name in ("source", "include"):
            (directory / name).symlink_to(ROOT / name, target_is_directory=True)
        source = (ROOT / "source/server/letofunc.c").read_text()
        anchor = "            if( bApplyFailed || pUStru->iHbError || hb_vmRequestQuery() )"
        if source.count(anchor) != 1:
            raise RuntimeError("Transaction apply site changed.")
        source = "#include <unistd.h>\n" + source.replace(
            anchor,
            "            if( i == 0 ) { SELF_FLUSH( pArea ); _exit( 86 ); }\n" + anchor,
        )
        (directory / "fault.c").write_text(source)
        project = (ROOT / "letodb.hbp").read_text()
        project = project.replace("-obin/letodb", "-o" + str(directory / "letodb"))
        project = project.replace("source/server/letofunc.c", "fault.c")
        (directory / "fault.hbp").write_text(project)
        subprocess.run(["hbmk2", str(directory / "fault.hbp")], cwd=ROOT, check=True)
        subprocess.run(
            ["hbmk2", str(ROOT / "tests/test_transaction_crash.prg"),
             "-L" + str(ROOT / "lib"), "-lrddleto", "-mt", "-o" + str(directory / "test")],
            cwd=ROOT, check=True,
        )
        data = directory / "data"
        data.mkdir()
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        (directory / "letodb.ini").write_text(
            f"[MAIN]\nIP = 127.0.0.1\nPort = {port}\nDataPath = {data}\n"
            "Share_Tables = 1\nNo_Save_WA = 1\nPass_for_Login = 0\n"
        )
        executable = directory / "letodb"

        def start():
            subprocess.run([str(executable)], cwd=directory, check=True, timeout=15)
            for _ in range(100):
                if list(server_pids(executable, directory)):
                    time.sleep(1)
                    return
                time.sleep(0.05)
            raise RuntimeError("Disposable server did not start.")

        def run(mode, check=True):
            return subprocess.run([str(directory / "test"), str(port), mode, "--disposable"],
                                  cwd=directory, check=check, timeout=60)

        try:
            start()
            run("seed")
            run("write", check=False)
            for _ in range(100):
                if not list(server_pids(executable, directory)):
                    break
                time.sleep(0.05)
            else:
                raise RuntimeError("Injected crash did not occur.")
            start()
            run("verify")
        finally:
            for sig in (signal.SIGTERM, signal.SIGKILL):
                for pid in server_pids(executable, directory):
                    try:
                        os.kill(pid, sig)
                    except ProcessLookupError:
                        pass
                time.sleep(0.3)


if __name__ == "__main__":
    main()
