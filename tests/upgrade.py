"""Run the packaged updater in a disposable home. Never touch /Applications."""
from pathlib import Path
import hashlib
import json
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile

release=Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as tmp:
    home=Path(tmp).resolve()
    feed=home/"updates"
    shutil.copytree("updates",feed)
    manifest=feed/"mac.json"
    data=json.loads(manifest.read_bytes())
    version=data["version"]
    name=f"Cueframe-{version}-macos-arm64.zip"
    archive=feed/name
    shutil.copyfile(release/name,archive)
    assert hashlib.sha256(archive.read_bytes()).hexdigest()==data["sha256"]
    app=home/"Applications/Cueframe.app"
    subprocess.run(["ditto","build/Cueframe.app",app],check=True)
    info=app/"Contents/Info.plist"
    binary=app/"Contents/MacOS/cueframe-apple"
    def run(code):
        assert app.resolve().parent.parent==home
        result=subprocess.run([binary,"install-update",feed],env=dict(os.environ,HOME=str(home)),timeout=50)
        assert result.returncode==code,(code,result.returncode)
        assert not list(app.parent.glob(".cueframe-update-*"))
    run(0)
    old=plistlib.loads(info.read_bytes())
    old["CFBundleShortVersionString"]="0.0.1"
    info.write_bytes(plistlib.dumps(old))
    subprocess.run(["codesign","--force","--deep","-s","-",app],check=True)
    original=manifest.read_bytes()
    manifest.write_bytes(original+b" ")
    run(3)
    manifest.write_bytes(original)
    with archive.open("ab") as f:
        f.write(b"corrupt")
    run(5)
    assert plistlib.loads(info.read_bytes())==old
    shutil.copyfile(release/name,archive)
    run(0)
    assert plistlib.loads(info.read_bytes())["CFBundleShortVersionString"]==version
    subprocess.run(["codesign","--verify","--deep","--strict",app],check=True)
    subprocess.run([app/"Contents/MacOS/cueframe","verify",app/"Contents/Resources/Example"],check=True)
    run(0)
    print("Update passed for current version, tampered manifest, altered ZIP, installation and repeat check")
