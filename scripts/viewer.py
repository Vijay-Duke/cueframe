"""Build the optional desktop client against the same Blood sources as the app."""
import os
import pathlib
import shutil
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
windows = os.name == "nt"
compiler = "blood.exe" if windows else str(root / "scripts/blood")
binary = "cueframe-viewer.exe" if windows else "cueframe-viewer"
(root/"build").mkdir(exist_ok=True)
with tempfile.TemporaryDirectory() as stage:
    folder = pathlib.Path(stage)
    for file in (root/"viewer").iterdir():
        if file.is_file():
            shutil.copyfile(file,folder/file.name)
    for file in (root/"core").glob("*.blood"):
        if file.name not in ("main.blood","cli.blood","record.blood"):
            shutil.copyfile(file,folder/file.name)
    for name in ("storage","launch","paint"):
        shutil.copyfile(root/"engine"/(name+".blood"),folder/(name+".blood"))
    for args in [["check"],["test"],["build","-o",binary]]:
        subprocess.run([compiler,*args],cwd=folder,check=True)
    shutil.copy2(folder/binary,root/"build"/binary)
