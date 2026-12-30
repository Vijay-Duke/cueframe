"""Exercise studio preferences and conflict rollback without taking over OS keys."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

project=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    for group in ["viewer","engine","core"]:
        shutil.copytree(project/group,root/group,ignore=shutil.ignore_patterns(".blood",".build"))
    (root/"scripts").mkdir()
    shutil.copy(project/"scripts/viewer.py",root/"scripts")
    (root/"scripts/blood").symlink_to(project/"scripts/blood")
    session=root/"viewer/session.blood"
    s=session.read_text().replace("sh.unregister_hotkey(","fake_remove(").replace("sh.register_hotkey(","fake_key(")
    assert s.count("fake_key(")==6 and s.count("fake_remove(")==1
    session.write_text(s+'''
priv fn fake_remove(_id:u32) -> bool {true}
// Simulate a reserved Q on macOS. All other keys are available.
priv fn fake_key(id:u32,key:u32,_mods:ui.Mods) -> bool {id!=1 || key!=12}
''')
    run=root/"viewer/run.blood"
    text=run.read_text()
    assert text.count("        s.prefs=prefs\n")==1
    run.write_text(text.replace("        s.prefs=prefs\n",'''        s.prefs=prefs
        if snapshot {
            for k in LETTERS {
                if code(k)==999 {return 21}
            }
            s.prefs.alt=true
            s.prefs.record_key="w"
            s.prefs.paste_key="u"
            s.pending="prefs"
            let _=more(mut sh,mut s)
            let saved=cueframe.json_file<Prefs>(prefs_file()) ?? return 22
            if !saved.alt || saved.record_key!="w" || saved.paste_key!="u" {return 23}
            for invalid in ["u","q","4",""] {
                s.notice=""
                s.prefs.record_key=invalid.clone()
                s.pending="prefs"
                let _=more(mut sh,mut s)
                if s.notice.is_empty() || s.prefs.record_key!="w" || !s.prefs.alt {return 24}
                if invalid=="q" && !s.notice.contains("Restored") {return 25}
            }
            s.prefs.paste=false
            s.prefs.record_key="u"
            s.pending="prefs"
            let _=more(mut sh,mut s)
            return 0
        }
'''.replace('LETTERS',json.dumps(list("abcdefghijklmnopqrstuvwxyz")))))
    subprocess.run(["python3",root/"scripts/viewer.py"],cwd=root,check=True,timeout=300)
    library=root/"library"
    env=dict(os.environ,HOME=str(root),CUEFRAME_HOME=str(library))
    subprocess.run([root/"build/cueframe-viewer",project/"assets/Example","--snapshot","fixture"],
                   env=env,cwd=root,check=True,timeout=30)
    prefs=json.loads((library/".studio.json").read_text())
    assert not prefs.get("paste",True) and prefs["record_key"]=="u"
    print("All letter keys, custom modifiers, duplicate and reserved key recovery, invalid input and disabled paste passed")
