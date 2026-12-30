"""Exercise the public Windows zip or Linux tarball on a disposable runner."""
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import subprocess
import sys
import tarfile
import tempfile
import zipfile

version = re.search(r'version:\s*"([^"]+)"',Path("package.blood").read_text())[1]
windows = sys.platform == "win32"
arch = "arm64" if platform.machine().lower() in ("arm64","aarch64") else "x64"
stem = f"Cueframe-{version}-" + ("windows-x64" if windows else "linux-"+arch)
package = stem + (".zip" if windows else ".tar.gz")
with tempfile.TemporaryDirectory() as tmp:
    work=Path(tmp)
    candidate=os.environ.get("CUEFRAME_TEST_BINARY")
    if candidate:
        app=Path(candidate).resolve()
    else:
        subprocess.run(["gh","release","download","v"+version,"--pattern",package,
                    "--pattern","SHA256SUMS.txt","--dir",tmp],check=True)
        expected = hashlib.sha256((work/package).read_bytes()).hexdigest()
        assert f"{expected}  {package}" in (work/"SHA256SUMS.txt").read_text().splitlines()
        if windows:
            with zipfile.ZipFile(work/package) as z:
                z.extractall(work)
        else:
            with tarfile.open(work/package) as t:
                t.extractall(work,filter="data")
        app=work/stem/("cueframe.exe" if windows else "cueframe")
    models=work/"speech models"
    env=dict(os.environ,CUEFRAME_HOME=str(work/"captures"),CUEFRAME_MODEL_DIR=str(models))
    env.pop("GH_TOKEN",None)
    def run(*args):
        subprocess.run(args,env=env,cwd=work,timeout=180,check=True)
    run(app,"--version")
    run(app,"verify",(Path.cwd() if candidate else app.parent)/"assets/Example")
    run(app,"speech-model","--parakeet","--install")
    for i in (0,1):
        wav,=models.glob(f"*/test_wavs/{i}.wav")
        clip=work/f"test-{i}.mp4"
        dest=work/f"output-{i}.scrawl"
        run("ffmpeg","-v","error","-f","lavfi","-i","color=c=blue:s=320x180:r=10",
            "-i",wav,"-shortest","-c:v","libx264","-pix_fmt","yuv420p","-c:a","aac",clip)
        run(app,"import",clip,"--out",dest,"--parakeet")
        run(app,"verify",dest)
        doc=json.loads((dest/"scrawl.json").read_text(encoding="utf-8"))
        speech=doc["transcript"]
        assert "parakeet" in speech["source"] and speech["text"].strip()
        words=speech["words"]
        assert all(0<=w["t0"]<=w["t1"]<=doc["durationMs"] for w in words)
        if i==0:
            assert len(words)>=20
        else:
            assert len(words)==3 and speech["text"].strip().lower().rstrip(".")=="i love you"
        print(package, i, len(words),"timed words",flush=True)
