"""Replay deterministic input through the Mac monitor and a private pasteboard.

Build an isolated copy so the shipped program has no fixture path. Only replace
the input, timer, event observer and OS paste destination. No screen or mic is
recorded, no key events are posted and no general pasteboard is accessed.
"""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

base = Path(__file__).resolve().parents[1]

def patch(path,*pairs):
    text=path.read_text()
    for old,new in pairs:
        assert old in text,old
        text=text.replace(old,new)
    path.write_text(text)

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    code=root/"native"
    shutil.copytree(base/"native",code,ignore=shutil.ignore_patterns(".blood",".build"))
    patch(code/"main.blood",('if op=="guide" ||',r'''
            if op=="chip" {return if paste_chip(args[1]) {0} else {11}}
            if op=="replay" {
                let log=Log {target:Target {mode:"window"}}
                let ok=monitor(mut log,objc.CgRect.new(100.0,100.0,640.0,480.0),args,args[1],1.0)
                std.sys.Stdio.write_out(std.json.encode(log)) ?? return 2
                return if ok {0} else {11}
            }
            if op=="guide" ||'''))
    patch(code/"monitor.blood",
          ('let start = std.sys.Clock.now()', 'let time:u64=0'),
          ('let now = (std.sys.Clock.now()-start)/1000000',
           '''time+=50
        let now=time
        let op=args[2]
        let pen=now>=100 && now<=350
        let straight=now>=500 && now<=750
        let pinning=now>=900 && now<=1050
        let marking=now>=1250 && now<=1350'''),
          ('Cocoa.key(0,53)','op=="escape" && now==200'),
          ('Cocoa.flags(0)','if pen || pinning {131072u64} else if straight || marking || now==2000 {655360u64} else if op=="undo" && now>=1800 {1048576u64} else {0u64}'),
          ('Cocoa.key(0,1)','now==2000'),
          ('Cocoa.key(0,6)','now>=1800'),
          ('Cocoa.key(0,46)','marking'),
          ('Cocoa.down(0,1)','false'),
          ('Cocoa.down(0,0)','((op.starts_with("switch") || op=="cancel" || op=="finish") && now==450 || now==950 || now==1500 || (now>=1650 && now<=1700))'),
          ('let p = pointer()', '''let p=if op.starts_with("switch") && now==450 {
            objc.CgPoint {x:hud.bar.origin.x+20.0+79.0*(std.num.parse_u64(args[3]) ?? 0).to_f64(),y:hud.bar.origin.y+54.0}
        } else if (op=="cancel" || op=="finish") && now==450 {
            objc.CgPoint {x:hud.bar.origin.x+if op=="finish" {190.0} else {264.0},y:hud.bar.origin.y+17.0}
        } else {
            objc.CgPoint {x:if pen || straight || now==1750 {200.0+now.to_f64()/5.0} else {205.0},y:320.0}
        }'''),
          ('let observer=Scroll.observe(cls(c"NSEvent"),sel(c"addGlobalMonitorForEventsMatchingMask:handler:"),4194304,cb)','let observer:u64=0'),
          ('let scroll=System.counter(0,22)','let scroll:u64=0'),
          ('System.counter(0,22)','if now>=1600 {1u64} else {0u64}'))
    patch(code/"services.blood",
          ('msg(cls(c"NSPasteboard"),c"generalPasteboard")','msg(cls(c"NSPasteboard"),c"pasteboardWithUniqueName")'),
          ('Services.post(0,event)','let _=event'),
          ('let version=msg(pb,c"changeCount")','''let version=msg(pb,c"changeCount")
        if string(arg(pb,c"stringForType:",ns("public.utf8-plain-text")))!=args[1] {return 41}
        if arg(arg(pb,c"dataForType:",ns("public.png")),c"isEqualToData:",data)&1==0 {return 42}
        if args.contains("--conflict") {let _=msg(pb,c"clearContents")}
        defer {let _=msg(pb,c"releaseGlobally")}'''),
          ('!Services.trusted() || msg(pb,c"changeCount")','msg(pb,c"changeCount")'),
          ('let event = Services.keyboard(0,9,down)', '''if step==0 && arg(pb,c"dataForType:",ns("public.png"))==0 {return 43}
                if step==1 && string(arg(pb,c"stringForType:",ns("public.utf8-plain-text")))!=args[1] {return 44}
                let event = Services.keyboard(0,9,down)'''))
    # Replace the AX boundary with retained local objects. The real chip,
    # drag state, target role checks and focus comparison run unchanged.
    p=code/"services.blood"
    s=p.read_text().replace("&& paste_chip()", '&& paste_chip("deny")')
    body=s[s.index("pub fn paste_chip()"):]
    s=s[:s.index("pub fn paste_chip()")]
    for old,new in [
        ("paste_chip()", "paste_chip(mode:str)"),
        ("let p=pointer()", "let p=objc.CgPoint {x:270.0,y:270.0}"),
        ("Cocoa.key(0,53)",'mode=="escape"'),
        ("let q=pointer()", 'let q=objc.CgPoint {x:if mode=="outside" {1.0} else {270.0},y:222.0}'),
        ("Cocoa.down(0,0)", "(_i==0)"),
        ("!Services.trusted()", 'mode=="deny"'),
        ("System.ax_system()", 'msg(cls(c"NSObject"),c"new")'),
        ("let element:u64=0",'let element=msg(cls(c"NSObject"),c"new")'),
        ("System.element(system,q.x.to_f32(),q.y.to_f32(),mut element)", "0i32"),
        ("let role:u64=0", 'let role=msg(ns(mode),c"retain")'),
        ('System.attribute(element,ns("AXRole"),mut role)', "0i32"),
        ("Services.pid(element,mut pid)", "0i32"),
        ('arg(cls(c"NSRunningApplication"),c"runningApplicationWithProcessIdentifier:",pid.to_u64())', 'element'),
        ('arg(app,c"activateWithOptions:",2)', '1u64'),
        ('Services.focus(element,ns("AXFocused"),arg(cls(c"NSNumber"),c"numberWithBool:",1))','0i32'),
        ('let focused:u64=0','let focused=msg(if mode=="AXComboBox" {system} else {element},c"retain")'),
        ('System.attribute(system,ns("AXFocusedUIElement"),mut focused)','0i32')
    ]:
        assert old in body,old
        body=body.replace(old,new)
    p.write_text(s+body)
    binary=root/"fixture"
    subprocess.run([base/"scripts/blood","build","-o",binary],cwd=code,check=True)
    def replay(op,*args,expect=0):
        proc=subprocess.run([binary,"replay",root/"temp",op,*args,"--switch","--ms","2400"],
                            capture_output=True,text=True,timeout=12)
        assert proc.returncode==expect,(op,proc.returncode,proc.stderr)
        return json.loads(proc.stdout)
    doc=replay("complete")
    assert doc["durationMs"]==2000 and doc["flags"]==[1250],doc
    assert [e["kind"] for e in doc["events"]]==["click","scroll","drag"],doc
    assert len(doc["strokes"])==3 and len(doc["strokes"][0]["pts"])>6,doc
    assert len(doc["strokes"][1]["pts"])==6 and doc["strokes"][2]["pin"]==1
    assert len(replay("undo")["strokes"])==2
    assert replay("escape",expect=11)["durationMs"]==200
    assert replay("cancel",expect=11)["durationMs"]==450
    assert replay("finish")["durationMs"]==450
    for i,choice in enumerate(["area","window","screen","iphone"]):
        replay("switch",str(i),expect=11)
        switch=root/"temp.switch"
        assert switch.read_text()=="--"+choice
        switch.unlink()
    for role in ["AXTextField","AXTextArea","AXComboBox","AXButton","deny","outside","escape"]:
        proc=subprocess.run([binary,"chip",role],timeout=10)
        assert proc.returncode==(0 if role in ["AXTextField","AXTextArea"] else 11),role
    for extra,expected in [([],0),(["--paste"],0),(["--paste","--conflict"],4)]:
        proc=subprocess.run([binary,"clipboard","Fixture text",base/"assets/cueframe.png",*extra],timeout=10)
        assert proc.returncode==expected
    print(" Monitor replay, four switches, timed marks, undo, finish, cancel, private PNG/text clipboard and conflict passed")
