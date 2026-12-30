"""Exercise the packaged menu process with a temporary library and its own viewer."""
from pathlib import Path
import os
import subprocess
import tempfile
import time

root=Path(__file__).resolve().parents[1]
app=Path(os.environ.get("CUEFRAME_DIR",root/"build/Cueframe.app/Contents/MacOS")).resolve()
with tempfile.TemporaryDirectory() as tmp:
    work=Path(tmp)
    library=work/"captures"
    library.mkdir()
    env=dict(os.environ,CUEFRAME_HOME=str(library),TMPDIR=tmp,CUEFRAME_OUTBOX=str(work/"outbox"))
    result=subprocess.check_output([app/"cueframe","demo"],text=True,env=env).strip()
    assert Path(result).resolve().parent==library.resolve()
    proc=subprocess.Popen([app/"cueframe-apple","tray"],env=env)
    try:
        for _ in range(300):
            directory=next(work.glob(f"cue-panel-{proc.pid}-*"),None)
            if directory is not None:
                break
            assert proc.poll() is None
            time.sleep(.05)
        assert directory is not None
        path=directory/"command"
        for action in ["library","recent-0","settings-general","settings-recording","settings-storage",
                       "settings-permissions","settings-agents","settings-about","latest","quit"]:
            path.write_text(action)
            for _ in range(300):
                if not path.exists():break
                assert proc.poll() is None
                time.sleep(.05)
            assert not path.exists(),action
            print("Studio accepted",action)
        assert proc.wait(timeout=10)==0 and not directory.exists()
    finally:
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=5)
