"""Validate atomic managed local SQL batches on disposable Linux DBFs."""
from pathlib import Path
import os
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parent.parent
library = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else root / "lib/librddleto.a"
if not sys.platform.startswith("linux"):
    raise SystemExit("Use Executar-SQLLocalBatch-Windows.ps1 on Windows.")
with tempfile.TemporaryDirectory(prefix="leto-batch-") as temp:
    work = Path(temp)
    client = work / "client"
    subprocess.run(["hbmk2", str(root / "tests/test_sql_local_batch.prg"),
                    str(library), "-lssl", "-lcrypto", "-mt", "-gtstd",
                    "-o" + str(client)], cwd=root, check=True)
    env = dict(os.environ, LETO_LOCAL_INCREMENTAL="1")
    for step in ("seed", "commit", "rollback", "interrupt", "recover"):
        subprocess.run([str(client), step, "--disposable"], cwd=work,
                       env=env, check=True, timeout=60)
        if step == "interrupt" and not (work / ".letodb-tx-active").is_dir():
            raise RuntimeError("Snapshot journal missing")
    if (work / ".letodb-tx-active").exists():
        raise RuntimeError("Journal not retired")
print("Managed local SQL batch: PASS")
