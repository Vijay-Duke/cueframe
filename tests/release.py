"""Inspect all downloaded Cueframe distributions, including architecture and paths."""
import hashlib
import json
import subprocess
from pathlib import Path, PurePosixPath
import re
import sys
import tarfile
import zipfile

base=Path(sys.argv[1])
root=Path(__file__).resolve().parents[1]
version=re.search(r'version:\s*"([^"]+)"',(root/"package.blood").read_text())[1]
prefix=f"Cueframe-{version}-"
manifest=base/"SHA256SUMS.txt"
checksums={}
for line in manifest.read_text().splitlines():
    digest, filename=line.split("  ",1)
    assert filename==Path(filename).name and filename not in checksums
    assert re.fullmatch("[0-9a-f]{64}",digest)
    assert hashlib.sha256((base/filename).read_bytes()).hexdigest()==digest,filename
    checksums[filename]=digest
assert len(checksums)==9
feed=root/"updates"
payload=json.loads((feed/"mac.json").read_bytes())
assert payload=={"version":version,"sha256":checksums[prefix+"macos-arm64.zip"]}
subprocess.run(["openssl","dgst","-sha256","-verify",feed/"mac.pem","-signature",feed/"mac.sig",feed/"mac.json"],check=True)
arch=(root/"packaging/arch/PKGBUILD").read_text()
assert "pkgver="+version+"\n" in arch
assert hashlib.sha256((root/"LICENSE").read_bytes()).hexdigest() in arch
assert checksums[prefix+"macos-arm64.dmg"] in (root/"Casks/cueframe.rb").read_text()
assert b"/Users/" not in (base/"Invite.html").read_bytes()

def safe(path):
    name=PurePosixPath(path)
    assert not name.is_absolute() and ".." not in name.parts
    assert not name.name.endswith((".swift",".swiftmodule",".DS_Store",".env"))
    assert not set(name.parts) & {".git",".tgrep",".codegraph","__MACOSX"}

for name in checksums:
    if not name.endswith(".zip"):
        continue
    with zipfile.ZipFile(base/name) as z:
        assert z.testzip() is None
        for member in z.namelist():
            safe(member)
        if "windows" in name:
            for exe in ("cueframe.exe","cueframe-win.exe","cueframe-viewer.exe"):
                image=z.read(f"{name[:-4]}/{exe}")
                offset=int.from_bytes(image[60:64],"little")
                assert image[:2]==b"MZ" and image[offset:offset+6]==b"PE\x00\x00\x64\x86"
        elif "macos" in name:
            for exe in ("cueframe","cueframe-viewer","cueframe-apple"):
                image=z.read(f"{name[:-4]}/Cueframe.app/Contents/MacOS/{exe}")
                assert image[:8]==bytes.fromhex("cffaedfe0c000001")
        else:
            assert name==f"CueframeKit-{version}.xcframework.zip"
            headers=[z.read(m) for m in z.namelist() if m.endswith("CueframeKit.h")]
            assert len(headers)==2 and headers[0]==headers[1] and b"cue_observe" in headers[0]

def linux(image,machine):
    assert image[:5]==b"\x7fELF\x02" and int.from_bytes(image[18:20],"little")==machine

for arch,machine in (("arm64",183),("x64",62)):
    stem=prefix+"linux-"+arch
    image=stem+".AppImage"
    assert checksums[image] in (root/"packaging/arch/PKGBUILD").read_text()
    linux((base/image).read_bytes(),machine)
    with tarfile.open(base/(stem+".tar.gz")) as t:
        for member in t:
            safe(member.name)
            assert member.isfile() or member.isdir()
        for exe in ("cueframe","cueframe-linux","cueframe-panel","cueframe-viewer"):
            member=t.getmember(f"{stem}/{exe}")
            assert member.mode&0o111
            linux(t.extractfile(member).read(32),machine)
print("Verified 9 release assets, checksums, CLI and GUI architectures, package pins and both SDK headers")
