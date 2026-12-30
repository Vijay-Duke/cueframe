"""Check CLI installation and packaged skill without modifying a real home."""
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[1]
folder = Path(os.environ.get("CUEFRAME_DIR",root/"build/Cueframe.app/Contents/MacOS")).resolve()
resources = folder.parent/"Resources"
with TemporaryDirectory() as tmp:
    home = Path(tmp)
    env = dict(os.environ, HOME=tmp, CUEFRAME_HOME=str(home/"captures"))
    def run(*args):
        return subprocess.check_output(args, env=env, timeout=10, cwd=tmp)
    helper = folder/"cueframe-apple"
    cli = home/".local/bin/cueframe"
    assert b"Installed" in run(helper,"install")
    assert cli.is_symlink() and cli.resolve() == folder/"cueframe"
    assert run(cli,"skill").strip() == (resources/"SKILL.md").read_bytes().strip()
    assert run(cli,"skill").strip() == (root/"assets/SKILL.md").read_bytes().strip()
    assert b"left in place" in run(helper,"install")
    cli.unlink()
    other = home/"other"
    other.write_text("existing command")
    cli.symlink_to(other)
    assert b"left in place" in run(helper,"install")
    assert cli.resolve()==other.resolve() and other.read_text()=="existing command"
    cli.unlink()
    cli.write_text("keep me")
    assert b"left in place" in run(helper,"install")
    assert cli.read_text()=="keep me"
print("Installed CLI, packaged skill, repeat install, existing symlink and existing file passed")
