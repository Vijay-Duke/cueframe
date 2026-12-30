"""Exercise the packaged menu process with a temporary library and its own viewer."""
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import time

root=Path(__file__).resolve().parents[1]
app=Path(os.environ.get("CUEFRAME_DIR",root/"build/Cueframe.app/Contents/MacOS")).resolve()
with tempfile.TemporaryDirectory() as tmp:
    work=Path(tmp)
    library=work/"captures"
    library.mkdir()
    env=dict(os.environ,HOME=tmp,CUEFRAME_HOME=str(library),TMPDIR=tmp,CUEFRAME_OUTBOX=str(work/"outbox"))
    result=subprocess.check_output([app/"cueframe","demo"],text=True,env=env).strip()
    assert Path(result).resolve().parent==library.resolve()
    for i in range(4):
        shutil.copytree(result, library/f"another-{i}.scrawl")
    interrupted=library/"interrupted.scrawl"
    interrupted.mkdir()
    shutil.copyfile(root/"assets/invite.mp4",interrupted/"recording.mp4")
    checkpoint=interrupted/"unfinished.json"
    checkpoint.write_text('{"video":"recording.mp4","durationMs":9000}')
    old=time.time()-45
    os.utime(checkpoint,(old,old))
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
        for _ in range(600):
            if (interrupted/"scrawl.json").exists() and not checkpoint.exists():
                break
            assert proc.poll() is None
            time.sleep(.05)
        subprocess.run([app/"cueframe","verify",interrupted],env=env,check=True)
        assert not checkpoint.exists()
        print("Recovered interrupted recording on launch")
        for action in ["library","recent-4","route-2","recent-0","settings-general","settings-recording","settings-storage",
                       "settings-permissions","settings-agents","settings-about","latest","export-latest","quit"]:
            path.write_text(action)
            for _ in range(300):
                if not path.exists():break
                assert proc.poll() is None
                time.sleep(.05)
            assert not path.exists(),action
            print("Studio accepted",action)
            if action=="export-latest":
                saw_progress=False
                for _ in range(250):
                    stats=directory/"command.progress"
                    if stats.exists() and "%" in stats.read_text():
                        saw_progress=True
                    videos=list(work.glob("Movies/Cueframe/*.mp4"))
                    assert proc.poll() is None
                    if len(videos)==1:
                        probe=subprocess.run(["ffprobe","-v","error","-show_entries","format=duration",
                            "-of","csv=p=0",videos[0]],capture_output=True,text=True)
                        if probe.returncode==0 and float(probe.stdout)>8:
                            break
                    time.sleep(.1)
                else:
                    raise AssertionError("Latest capture was not exported as a playable video")
                assert saw_progress
                print("Verified menu export",probe.stdout.strip(),"seconds")
        assert proc.wait(timeout=10)==0 and not directory.exists()
    finally:
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=5)
