"""Run the actual Blood policy branches with synthetic macOS services.

No real recording, volume, permissions or login services are called. This tests
policy and reply handling only. A change to a seam fails fixture construction.
"""
from pathlib import Path
import shutil
import subprocess
import tempfile

root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    code=Path(tmp)/"apple"
    shutil.copytree(root/"native",code,ignore=shutil.ignore_patterns(".blood",".build"))
    def patch(file, *changes):
        p=code/(file+".blood")
        s=p.read_text()
        for left,right in changes:
            assert left in s,left
            s=s.replace(left,right)
        p.write_text(s)

    patch("capture",
          ('let share = content()', 'let share=msg(cls(c"NSObject"),c"new")'),
          ('let displays = msg(share,c"displays")','let displays=arg(cls(c"NSArray"),c"arrayWithObject:",share)'),
          ('let mouse = pointer()','let mouse=objc.CgPoint {x:15.0,y:15.0}'),
          ('area=pick_area(displays,display)','area=objc.CgRect.new(50.0,60.0,400.0,200.0)'),
          ('let frame = Cocoa.frame(screen,sel(c"frame"))','let frame=objc.CgRect.new(0.0,0.0,1024.0,768.0)'),
          ('log.target.displayId=msg(screen,c"displayID")','log.target.displayId=42'),
          ('let apps = msg(share,c"applications")','''let apps=msg(cls(c"NSMutableArray"),c"new")
            for item in ["Other","Cueframe","cueframe-viewer","com.apple.SecurityAgent","com.apple.UserNotificationCenter","com.apple.CoreServicesUIAgent","com.apple.notificationcenterui","Reader"] {set(apps,c"addObject:",ns(item))}'''),
          ('string(msg(app,c"applicationName"))','string(app)'),
          ('string(msg(app,c"bundleIdentifier"))','string(app)'),
          ('msg(app,c"processID")==std.sys.Process.pid().to_u64()', 'j==0'),
          ('filter=Cocoa.three(filter,sel(c"initWithDisplay:excludingApplications:exceptingWindows:"),screen,exclude,msg(cls(c"NSArray"),c"array"))',
           '''if msg(exclude,c"count")!=7 || arg(exclude,c"containsObject:",ns("Reader"))&1!=0 {return 31}'''),
          ('let scale = std.num.min(2.0,3840.0/std.num.max(rect.size.width,rect.size.height))',
           '''if args.contains("--recent") || args.contains("--area") {
        if rect.origin.x!=50.0 || rect.origin.y!=60.0 || rect.size.width!=400.0 || rect.size.height!=200.0 {return 32}
        return 0
    }
    let scale = std.num.min(2.0,3840.0/std.num.max(rect.size.width,rect.size.height))'''))
    patch("environment",
          ('System.default_device(1,Property {selector:0x644f7574},0,0,mut size,mut id)','fake_default(mut id)'),
          ('System.volume(id,key,0,0,mut size,mut original)','fake_read(0.8,mut original)'),
          ('System.volume(device,key,0,0,mut size,mut current)','fake_read(if device==1 {0.2} else {0.5},mut current)'),
          ('System.adjust(id,key,0,0,4,mut v)','write_step(v)'),
          ('System.adjust(device,key,0,0,4,mut v)','write_step(v)'),
          ('pub fn dim(','''priv fn fake_default(mut id:u32) -> i32 {id=1;0}
priv fn fake_read(value:f32,mut actual:f32) -> i32 {actual=value;0}
priv fn write_step(value:f32) -> i32 needs {Cocoa} {
    let state=msg(cls(c"NSThread"),c"currentThread")
    let store=msg(state,c"threadDictionary")
    let text=string(arg(store,c"objectForKey:",ns("steps")))
    let _=Cocoa.pair(store,sel(c"setObject:forKey:"),ns("$text ${(value*100.0+0.5).to_u64()}"),ns("steps"))
    0
}
pub fn dim('''))
    patch("settings",
          ('if !exe.contains(".app/Contents/MacOS/")','if op=="install" && !exe.contains(".app/Contents/MacOS/")'),
          ('let service=msg(cls(c"SMAppService"),c"mainAppService")','let service=cls(c"NSObject")'),
          ('msg(service,c"status")==1','op=="registered"'),
          ('if arg(service,selector,0)&1==0','if sel(selector)!=if op=="registered" {sel(c"unregisterAndReturnError:")} else {sel(c"registerAndReturnError:")} || op=="failed"'),
          ('if !input_access()','if uid=="denied"'),
          ('arg(cls(c"AVCaptureDevice"),c"defaultDeviceWithMediaType:",ns("soun"))','1u64'),
          ('arg(cls(c"AVCaptureDevice"),c"deviceWithUniqueID:",ns(uid))','if uid=="present" {2u64} else {0u64}'),
          ('arg(requested,c"hasMediaType:",ns("soun"))&1==1','requested==2'),
          ('if device==0 {return 2}', '''if uid=="missing" {return if fallback && device==1 {0} else {33}}
    if uid=="present" {return if !fallback && device==2 {0} else {34}}
    if device==0 {return 2}'''),
          ('let app=string(msg(location,c"path")).ends_with(".app")','let app=true'),
          ('set(workspace,c"openURL:",arg(cls(c"NSURL"),c"URLWithString:",ns(url)))','let _=workspace'),
          ('needs {Cocoa,Services,std.sys.Stdio}', 'needs {Cocoa,Services,std.sys.Stdio,std.sys.Env}'),
          ('msg(alert,c"runModal")','1000u64'),
          ('let allowed=if recording {Cocoa.allowed()} else {Services.trusted()}','let allowed=std.os.args().contains("--granted")'),
          ('msg(again,c"runModal")','1001u64'))
    patch("main",('if op=="tray" ||', '''if op=="level" {
                let (id,original)=dim(0.2)
                restore(if args.contains("--changed") {2} else {id},original,0.2)
                let state=msg(cls(c"NSThread"),c"currentThread")
                std.sys.Stdio.write_out(string(arg(msg(state,c"threadDictionary"),c"objectForKey:",ns("steps")))) ?? return 7
                return 0
            }
            if op=="source" {return capture(args)}
            if op=="test-login" {return setting(args[1])}
            if op=="tray" ||'''))
    binary=code/"policy"
    subprocess.run([root/"scripts/blood","build","-o",binary],cwd=code,check=True)
    def run(*args,status=0):
        result=subprocess.run([binary,*args],capture_output=True,text=True,timeout=15)
        assert result.returncode==status,(args,result.returncode,result.stderr)
        return result.stdout.strip()

    take=code/"take"
    take.mkdir()
    run("source",take,"--recent",status=3)
    run("source",take,"--area")
    run("source",take,"--recent")
    (code/".cueframe-area-42.json").write_text("[10,50,1100,40]")
    run("source",take,"--recent",status=3)
    assert "requested" in run("test-login","off")
    assert "off" in run("test-login","registered")
    run("test-login","failed",status=9)
    for choice in ("present","missing","denied"):
        run("mic","watch","--mic",choice,status=1 if choice=="denied" else 0)
    assert run("permission","--granted")=="screen-ready"
    assert run("permission")=="relaunch"
    assert "enabled" in run("accessibility","--granted")
    down=list(range(74,19,-6))
    assert list(map(int,run("level").split()))==down+list(range(26,81,6))
    assert list(map(int,run("level","--changed").split()))==down
    print("Display exclusions, recent area, launch service, mic fallback, grant responses and volume ramps passed with test doubles")
