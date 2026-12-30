"""Local fixtures only. Never post to a session or open the user's recordings."""
import base64
import hashlib
import http.client
import socket
import secrets
import struct
import time
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from unittest.mock import patch

HERE = Path(__file__).resolve().parents[1]
APP = Path(os.environ.get("CUEFRAME_BIN", HERE / "build/cueframe")).absolute()
SC = Path(os.environ.get("SCRAWL_BIN", "/Applications/Scrawl.app/Contents/MacOS/scrawl"))


def run(*args, ok=True):
    result = subprocess.run([str(a) for a in args], capture_output=True, text=True, timeout=90)
    if (result.returncode == 0) != ok:
        raise AssertionError((args, result.returncode, result.stdout[:600], result.stderr[:800]))
    return result.stdout.strip() if ok else result.stderr


def cue(*args, ok=True):
    return run(APP, *args, ok=ok)


def manifest(path):
    return json.loads((path / "scrawl.json").read_text())


def png(path):
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    return tuple(int.from_bytes(data[i:i+4], "big") for i in (16,20))


class Integration(unittest.TestCase):
    @unittest.skipUnless(shutil.which("ffmpeg"), "requires FFmpeg")
    def test_timed_recorder(self):
        core = APP
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory) / "space in path.scrawl"
            run(core, "record", folder, "--duration", "1", "--source", "test", ok=False)
            self.assertFalse(folder.exists())
            run(core, "record", folder, "--duration", "3", "--source", "test")
            self.assertIn("4 frames", run(core, "verify", folder))
            self.assertIn("Timed sample", cue("inspect", folder))
            self.assertTrue((folder / "recording.mp4").is_file())
            self.assertEqual(png(folder / "contact-sheet.png")[0], 1464)
            run(core, "record", folder, "--duration", "3", "--source", "test", ok=False)

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory(prefix="cue test ü ")
        cls.d = Path(cls.tmp.name)
        os.environ["CUEFRAME_HOME"] = str(cls.d / "library")
        cls.root = Path(cue("demo"))
        cls.movie = cls.root / "recording.mp4"
        cls.doc = manifest(cls.root)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_usb(self):
        pending=self.d/"queue"
        pending.mkdir()
        timeline=json.dumps({"app":"Test device","markers":[1.3]}).encode()
        payload=struct.pack(">I",len(timeline))+timeline+self.movie.read_bytes()
        (pending/"take.pending").write_bytes(payload)
        with patch.dict(os.environ,CUEFRAME_HOME=str(self.d/"received")):
            for _ in range(2):
                self.assertIn("Verified 1",cue("usb","--from-directory",pending))
            entries=list((self.d/"received").glob("*.scrawl"))
            self.assertEqual(len(entries),1)
            self.assertEqual(manifest(entries[0])["target"]["app"],"Test device")
            (pending/"bad.pending").write_bytes(b"file")
            cue("usb","--from-directory",pending,ok=False)

    def test_library_setting(self):
        d=self.d/"configured"
        d.mkdir()
        folder=self.d/"custom"
        folder.mkdir()
        with patch.dict(os.environ,CUEFRAME_HOME=str(d)):
            (d/".studio.json").write_text(json.dumps({"folder":str(folder)}))
            self.assertEqual(Path(cue("demo")).parent,folder)
            self.assertIn("OK",cue("verify","latest"))
            (d/".studio.json").write_text(json.dumps({"folder":str(self.d/"missing")}))
            self.assertEqual(Path(cue("demo")).parent,d)

    def test_downloads(self):
        home=self.d/"fixture"
        d=home/"Downloads"
        d.mkdir(parents=True)
        shutil.copy(self.movie,d/"example.mp4")
        with patch.dict(os.environ,HOME=str(home)):
            cue("import","latest",ok=False)
            (d/"example.json").write_text('{"app":"AirDrop"}')
            self.assertEqual(manifest(Path(cue("import","latest")))["target"]["app"],"AirDrop")

    def test_ingest(self):
        with socket.socket() as sock:
            sock.bind(("127.0.0.1",0))
            port = sock.getsockname()[1]
        token = secrets.token_hex(24)
        home = self.d/"receiver"
        with patch.dict(os.environ,CUEFRAME_HOME=str(home),CUEFRAME_INGEST_TOKEN=token):
            qr = self.d/"link.png"
            link = cue("link","--scheme","example","--url",f"http://127.0.0.1:{port}","--qr",qr)
            self.assertTrue(link.startswith("example://scrawl?"))
            self.assertGreater(png(qr)[0],100)
            proc = subprocess.Popen([APP,"serve","--port",str(port)],stdout=subprocess.PIPE,stderr=subprocess.PIPE)
            try:
                def request(body=None,auth=token):
                    conn = http.client.HTTPConnection("127.0.0.1",port,timeout=20)
                    try:
                        conn.request("GET" if body is None else "POST","/ingest",body,{"Authorization":"Bearer "+auth})
                        response = conn.getresponse()
                        return response.status,json.loads(response.read())
                    finally:
                        conn.close()
                for i in range(100):
                    if proc.poll() is not None: self.fail(proc.stderr.read().decode())
                    try:
                        self.assertEqual(request(auth="bad")[0],401)
                        break
                    except ConnectionRefusedError: time.sleep(0.05)
                self.assertEqual(request()[0],200)
                self.assertEqual(request(b"12345")[0],400)
                log = json.dumps({"app":"TestApp","markers":[1.0]}).encode()
                body = struct.pack(">I",len(log))+log+self.movie.read_bytes()
                for _ in range(2):
                    status,reply = request(body)
                    self.assertEqual(status,200)
                    self.assertFalse(reply["delivered"])
                self.assertEqual(len(list(home.glob("*.scrawl"))),1)
                self.assertEqual(manifest(next(home.glob("*.scrawl")))["target"]["app"],"TestApp")
            finally:
                proc.terminate()
                proc.communicate(timeout=5)

    def test_discovery(self):
        tools=self.d/"local tools"
        tools.mkdir()
        script=tools/"tailscale"
        script.write_text("#!/bin/sh\necho 100.64.1.9\n")
        script.chmod(0o700)
        with patch.dict(os.environ,PATH=str(tools)+os.pathsep+os.environ["PATH"],CUEFRAME_INGEST_TOKEN="t"*40):
            link=cue("link","--scheme","checkout","--discover","--https-port","8443")
            self.assertIn("100.64.1.9%3A8443%2Fingest",link)
            cue("link","--scheme","checkout","--discover","--https-port","65536",ok=False)

    def test_dev_pages(self):
        with socket.socket() as sock:
            sock.bind(("127.0.0.1",0))
            port = sock.getsockname()[1]
        origin = "http://localhost:3000"
        args = ["dev","--labels","--port",str(port),"--session","ses_fixture","--origin"]
        with patch.dict(os.environ,CUEFRAME_ROUTING_DIR=str(self.d/"registrations")):
            cue(*args,"https://example.com:3000",ok=False)
            proc = subprocess.Popen([APP,*args,origin],stdout=subprocess.PIPE,stderr=subprocess.PIPE)
            def request(method,path,site=origin,body=None):
                conn = http.client.HTTPConnection("127.0.0.1",port,timeout=3)
                try:
                    conn.request(method,path,body,headers={"Origin":site})
                    response = conn.getresponse()
                    return response.status,response.read()
                finally:
                    conn.close()
            try:
                for _ in range(80):
                    try:
                        status,script = request("GET","/sdk.js")
                        break
                    except ConnectionRefusedError:
                        time.sleep(.05)
                else:
                    self.fail("Dev page service did not start")
                self.assertEqual(status,200)
                self.assertIn(b"document.hasFocus()",script)
                self.assertIn(b"pointerdown",script)
                if shutil.which("node"):
                    subprocess.run(["node","--check"],input=script,check=True)
                self.assertNotIn(b"ses_fixture",script)
                self.assertEqual(request("POST","/focus","https://evil.example")[0],400)
                cue("route","--registered",ok=False)
                self.assertEqual(request("POST","/focus")[0],200)
                route = json.loads(cue("route","--registered"))
                self.assertEqual(route["session"],"ses_fixture")
                self.assertFalse(route["automatic"])
                def register(tab,session,path="/focus"):
                    return request("POST",path,body=json.dumps(dict(tab=tab,session=session)))[0]
                self.assertEqual(register("old","ses_other"),400)
                self.assertEqual(register("a","ses_fixture"),200)
                self.assertEqual(register("b","ses_fixture"),200)
                self.assertEqual(register("a","ses_fixture","/blur"),200)
                self.assertEqual(json.loads(cue("route"))["tab"],"b")
                def label(tab,value):
                    return request("POST","/context",body=json.dumps({"tab":tab,"label":value}))[0]
                self.assertEqual(label("a","Wrong tab"),400)
                self.assertEqual(label("b","unsafe\nheading"),400)
                self.assertEqual(label("b","Send invite"),200)
                folder=self.d/"context.scrawl"
                folder.mkdir()
                shutil.copy(self.movie,folder/"recording.mp4")
                log={"durationMs":9000,"video":"recording.mp4","events":[
                    {"t":100,"kind":"click"},{"t":8970,"kind":"click"},
                    {"t":8980,"kind":"click","label":"Native wins"}],
                    "strokes":[{"t0":8900,"t1":8980,"pts":[4000,4000,0],"pin":1}]}
                (folder/"unfinished.json").write_text(json.dumps(log))
                cue("recover",folder,"record","--labels")
                doc=manifest(folder)
                self.assertEqual([e.get("label","") for e in doc["events"]],["","Send invite","Native wins"])
                self.assertEqual(doc["strokes"][0]["on"],"Send invite")
                self.assertEqual(register("b","ses_fixture","/blur"),200)
                self.assertFalse((self.d/"registrations/page-events.json").exists())
                cue("route",ok=False)
                self.assertEqual(request("POST","/focus")[0],200)
                self.assertEqual(request("POST","/blur")[0],200)
                cue("route","--registered",ok=False)
            finally:
                proc.terminate()
                proc.communicate(timeout=5)

    @unittest.skipUnless(shutil.which("ffmpeg"),"requires FFmpeg")
    def test_phone_compression(self):
        bundle = self.d/"mirror.scrawl"
        bundle.mkdir()
        path = bundle/"recording.mov"
        run("ffmpeg","-loglevel","error","-f","lavfi","-i","testsrc2=size=640x360:rate=24","-t","2",
            "-c:v","prores_ks","-profile:v","3",path)
        size = path.stat().st_size
        doc = dict(self.doc,video=path.name,durationMs=2000,device={"capture":"mirror"},strokes=[],events=[])
        (bundle/"scrawl.json").write_text(json.dumps(doc))
        self.assertIn("Compressed",cue("compress-phone",bundle))
        result = bundle/manifest(bundle)["video"]
        self.assertTrue(result.exists())
        self.assertLess(result.stat().st_size,size)
        cue("compress-phone",bundle,ok=False)
        cue("compress-phone",self.root,ok=False)


    @unittest.skipUnless(os.name=="posix" and os.uname().sysname=="Darwin","Mac project detection")
    def test_loopback_hint(self):
        directory = str(self.d.resolve())
        class Api(BaseHTTPRequestHandler):
            def do_GET(self):
                self.send_response(200)
                self.end_headers()
                self.wfile.write(json.dumps([{"id":"ses_local","directory":directory}]).encode())
            def log_message(self,*a): pass
        with HTTPServer(("127.0.0.1",0),Api) as api, patch.dict(os.environ,CUEFRAME_OPENCODE_PORT=str(api.server_port),OPENCODE_PASSWORD="",CUEFRAME_ROUTING_DIR=str(self.d/"empty")):
            threading.Thread(target=api.serve_forever,daemon=True).start()
            try:
                with socket.socket() as sock:
                    sock.bind(("127.0.0.1",0))
                    sock.listen()
                    port=sock.getsockname()[1]
                    old=os.getcwd()
                    try:
                        os.chdir(directory)
                        result=run(APP.resolve(),"route","--explain",self.root,"--url",f"http://localhost:{port}/?key=SECRET")
                        self.assertNotIn("SECRET",result)
                        self.assertNotIn(directory,result)
                        rank=json.loads(result)
                        self.assertEqual(rank["action"],"offer",rank)
                        self.assertEqual(rank["ladder"][0]["reasons"],["local server +85"])
                        other=cue("route","--explain",self.root,"--url",f"http://localhost:{port}@example.org")
                        self.assertEqual(json.loads(other)["action"],"keep")
                    finally:
                        os.chdir(old)
            finally:
                api.shutdown()

    def test_publisher(self):
        import sqlite3
        fixtures=self.d/"publisher"
        folder=fixtures/"pages"/"a's"
        folder.mkdir(parents=True)
        prefix="https://studio.example.test/reports/"
        db=fixtures/"history.db"
        cfg={"servers":{"https://studio.example.test/":str(self.d),prefix:str(folder.parent)},"history":str(db)}
        (fixtures/"sources.json").write_text(json.dumps(cfg))
        page=folder/"index.html"
        url=prefix+"a's/index.html"
        class Api(BaseHTTPRequestHandler):
            def do_GET(self):
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b'[{"id":"ses_first"},{"id":"ses_child","parentID":"ses_owner"},{"id":"ses_owner"}]')
            def log_message(self,*args): pass
        with HTTPServer(("127.0.0.1",0),Api) as api, patch.dict(os.environ,CUEFRAME_OPENCODE_PORT=str(api.server_port),OPENCODE_PASSWORD="",CUEFRAME_ROUTING_DIR=str(fixtures)):
            threading.Thread(target=api.serve_forever,daemon=True).start()
            def lookup(path=url):
                raw=cue("route","--explain",self.root,"--url",path+"?secret=FILTERME")
                self.assertNotIn("FILTERME",raw)
                return json.loads(raw)
            try:
                marker=folder/".opencode-session"
                marker.write_text("ses_first")
                page.write_text('<meta name="opencode-session" content="ses_child">')
                self.assertEqual(lookup()["session"],"ses_owner")
                page.write_text("Plain page")
                self.assertEqual(lookup()["session"],"ses_first")
                self.assertEqual(lookup(prefix+"../a's/index.html")["action"],"keep")
                (folder/"alias.html").symlink_to(page)
                self.assertEqual(lookup(prefix+"a's/alias.html")["action"],"keep")
                marker.unlink()
                if Path("/usr/bin/sqlite3").exists():
                    t=page.stat().st_mtime_ns//1000000
                    record={"content":[{"type":"tool","state":{"input":str(page.resolve())},"time":{"ran":t-200,"completed":t+100}}]}
                    with sqlite3.connect(db) as conn:
                        conn.executescript("CREATE TABLE session_message(session_id TEXT,type TEXT,time_created INTEGER,data TEXT); CREATE TABLE session_v2(id TEXT,parent_id TEXT); INSERT INTO session_v2 VALUES('ses_child','ses_owner'),('ses_owner',NULL);")
                        conn.execute("insert into session_message values(?,?,?,?)",("ses_child","assistant",t-220,json.dumps(record)))
                    digest=hashlib.sha256(db.read_bytes()).hexdigest()
                    found=lookup()
                    self.assertEqual(found["session"],"ses_owner",found)
                    self.assertEqual(found["ladder"][0]["reasons"],["publisher history +95"])
                    self.assertEqual(digest,hashlib.sha256(db.read_bytes()).hexdigest())
            finally:
                api.shutdown()

    def test_project(self):
        directory = str(self.d.resolve())
        visits = []
        class Api(BaseHTTPRequestHandler):
            def do_GET(self):
                visits.append(self.path)
                self.send_response(200)
                self.end_headers()
                self.wfile.write(json.dumps({"data":[
                    {"id":"ses_other","directory":"/wrong","time":{"updated":10}},
                    {"id":"ses_child","directory":directory,"parentID":"parent","time":{"updated":9}},
                    {"id":"ses_archived","directory":directory,"time":{"updated":8,"archived":9}},
                    {"id":"ses_last","location":{"directory":directory},"time":{"updated":4}},
                    {"id":"ses_old","directory":directory,"time":{"updated":1}},
                ]}).encode())
            def log_message(self,*a): pass
        with HTTPServer(("127.0.0.1",0),Api) as api, patch.dict(os.environ,CUEFRAME_OPENCODE_PORT=str(api.server_port),OPENCODE_PASSWORD=""):
            threading.Thread(target=api.serve_forever,daemon=True).start()
            try:
                self.assertEqual(cue("route","--project",directory),"ses_last")
                self.assertIn("%20",visits[0])
                with patch.dict(os.environ,CUEFRAME_ROUTING_DIR=str(self.d/"routing")):
                    rank=json.loads(cue("route","--explain",self.root,"--terminal",directory,"--viewed","ses_last"))
                    self.assertEqual(rank["action"],"send")
                    self.assertEqual(rank["session"],"ses_last")
                    self.assertEqual([item["session"] for item in rank["ladder"]],["ses_last","ses_old"])
                    tie=json.loads(cue("route",self.root,"--explain","--terminal",directory))
                    self.assertEqual(tie["action"],"offer")
                self.assertEqual(json.loads(cue("send",self.root,"--project",directory,"--dry-run"))["delivery"],"queue")
            finally:
                api.shutdown()

    def test_ssh_delivery(self):
        stub = self.d / "programs"
        stub.mkdir()
        log = self.d/"ssh-args"
        for name in ("ssh","scp"):
            script = stub/name
            script.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$TEST_LOG"\n'
                + ('test -s bundle/scrawl.json && test -s bundle/frames/frame-01.png && test ! -e bundle/unrelated\n' if name=="scp" else 'echo OK\n'))
            script.chmod(0o700)
        sample = self.d/"ssh bundle.scrawl"
        shutil.copytree(self.root,sample)
        (sample/"unrelated").write_text("private")
        with patch.dict(os.environ,PATH=str(stub)+os.pathsep+os.environ["PATH"],TEST_LOG=str(log)):
            args = ["send",sample,"--session","ses_remote","--ssh"]
            cue(*args,"-oBad",ok=False)
            cue(*args,"bad host",ok=False)
            cue(*args,"user@my-agent","--dry-run")
            self.assertFalse(log.exists())
            self.assertEqual(cue(*args,"user@my-agent"),"OK")
        rows=log.read_text().splitlines()
        self.assertEqual(len(rows),3)
        self.assertIn("StrictHostKeyChecking=yes",rows[0])
        self.assertIn("bundle/.",rows[1])
        self.assertIn("--session ses_remote",rows[2])
        (stub/"ssh").write_text("#!/bin/sh\necho /home/agent\n")
        with patch.dict(os.environ,PATH=str(stub)+os.pathsep+os.environ["PATH"],TEST_LOG=str(log)):
            remote=cue("send",sample,"--ssh","user@my-agent","--copy-remote")
            self.assertIn("/home/agent/Cueframe/cue-",remote)
            self.assertNotIn(str(self.d),remote)

    def test_hook(self):
        hook=self.d/"on capture"
        hook.write_text('#!/bin/sh\nprintf "%s\\n" "$1" >> "$TEST_LOG"\n')
        hook.chmod(0o700)
        path=self.d/"hook.scrawl"
        log=self.d/"hook.log"
        with patch.dict(os.environ,TEST_LOG=str(log)):
            cue("record",path,"--source","test","--duration",2,"--after",hook)
        self.assertEqual(log.read_text().splitlines(),[str(path.resolve())])
        cue("record","--area","--window","999","--silent",ok=False)

    def test_studio(self):
        viewer=APP.parent/"cueframe-viewer"
        snap=self.d/"exercise.png"
        run(viewer,self.root,"--snapshot",snap,"--exercise")
        self.assertGreater(png(snap)[0],1000)
        report=Path(str(snap)+".html").read_text()
        self.assertEqual(report.count("data:image/png"),1)
        self.assertNotIn("Open Invite teammates.",report)

    @unittest.skipUnless(os.name=="posix" and os.uname().sysname=="Darwin","Apple service")
    def test_vision(self):
        path=HERE/"assets/Example/frames/frame-04.png"
        text=run(APP.parent/"cueframe-apple","ocr",path)
        self.assertIn("invite",text.lower())
        self.assertIn("invitation sent",text.lower())

    @unittest.skipUnless(os.name=="posix" and os.uname().sysname=="Darwin","Apple service")
    def test_tray(self):
        for check in ("tray-check","card-check","guide-check"):
            run(APP.parent/"cueframe-apple",check)


    def test_delivery(self):
        dest = self.d/"delivery.scrawl"
        shutil.copytree(self.root,dest)
        records = []
        class Stub(BaseHTTPRequestHandler):
            def do_POST(self):
                records.append((self.path,json.loads(self.rfile.read(int(self.headers["Content-Length"])))))
                self.send_response(503 if len(records)==1 else 200)
                self.end_headers()
                self.wfile.write(b"{}")
            def log_message(self,*a): pass
        with HTTPServer(("127.0.0.1",0),Stub) as server:
            thread = threading.Thread(target=server.serve_forever,daemon=True)
            thread.start()

            queue = self.d/"outbox"
            with patch.dict(os.environ,CUEFRAME_OPENCODE_PORT=str(server.server_port),OPENCODE_PASSWORD="",CUEFRAME_OUTBOX=str(queue)):
                cmd = ["send",dest,"--session","ses_mock"]
                self.assertEqual(json.loads(cue(*cmd,"--dry-run"))["delivery"],"queue")
                self.assertEqual(records,[])
                self.assertIn("Queued",cue(*cmd,"--retry"))
                receipt = next(queue.glob("*.json"))
                self.assertEqual(json.loads(receipt.read_text())["attempts"],1)
                image=dest/"contact-sheet.png"
                original=image.read_bytes()
                data=json.loads(receipt.read_text())
                data["next"]=0
                receipt.write_text(json.dumps(data))
                image.write_bytes(original+b"changed")
                self.assertIn("changed",cue("retry"))
                self.assertEqual(len(records),1)
                image.write_bytes(original)
                self.assertIn("Sent",cue(*cmd))
                self.assertFalse(receipt.exists())
                self.assertIn("reroute",cue("send",dest,"--session","ses_wrong",ok=False))
                self.assertEqual(len(records),2)
                self.assertEqual(records[1][0],"/api/session/ses_mock/prompt")
                self.assertTrue(records[1][1]["files"][0]["uri"].endswith("contact-sheet.png"))
                server.shutdown()

    def test_portable_cli(self):
        tool = APP
        self.assertIn("OK",run(tool,"verify",self.root))
        self.assertIn("#4",run(tool,"search",self.root,"twice"))
        self.assertIn("data:image/png",run(tool,"report",self.root,"--select","2"))
        self.assertIn("Invalid frame selection",run(tool,"inspect",self.root,"--select","0",ok=False))
        self.assertNotIn("twice",run(tool,"inspect",self.root,"--no-narration"))
        self.assertEqual(len(json.loads(run(tool,"plan",self.root,"--mark",2))["times"]),9)

    def test_autocrop(self):
        original = self.d/"display.scrawl"
        shutil.copytree(self.root,original)
        doc = manifest(original)
        doc["target"]["mode"] = "display"
        doc["events"],doc["strokes"] = [],[]
        doc["windows"] = [{"t":0,"windows":[{"bounds":[100,40,640,400],"app":"Test","layer":0,"frontmost":True,"id":99}]}]
        (original/"scrawl.json").write_text(json.dumps(doc))
        dest = self.d/"cropped.scrawl"
        cue("autocrop",original,"--out",dest)
        self.assertEqual(png(dest/"frames-full/frame-01.png"),(1280,800))
        self.assertEqual(png(dest/"frames/frame-01.png"),(640,400))
        preview = Path(cue("autocrop",dest,"--serve","--no-open","--margin","0.22"))
        html = preview.read_text()
        self.assertIn('value="22"', html)
        self.assertNotIn("http:", html)
        self.assertNotIn(str(dest), html)
        self.assertIn("frames-full/frame-01.png", html)
        coords=[json.loads(data) for data in re.findall("data-boxes='([^']+)'", html)]
        self.assertEqual(len(coords), len(manifest(dest)["keyframes"]))
        for boxes,frame in zip(coords,manifest(dest)["keyframes"]):
            self.assertEqual(len(boxes),51)
            self.assertEqual(boxes[16], frame["crop"])
        cue("autocrop",dest,"--serve","--no-open","--margin","0.9",ok=False)
        if SC.exists(): run(SC,"inspect",dest,"--marks")
        full = self.d/"full.scrawl"
        cue("autocrop",original,"--full","--out",full)
        self.assertEqual(png(full/"frames/frame-01.png"),(1280,800))

    def test_demo(self):
        self.assertEqual(self.doc["durationMs"],9000)
        self.assertEqual(len(self.doc["keyframes"]),6)
        self.assertEqual(len(self.doc["marks"]),2)
        self.assertIn("Send invite",(self.root / "summary.md").read_text())
        self.assertTrue(png(self.root / "contact-sheet.png")[0] >= 1400)
        for f in self.doc["keyframes"]:
            self.assertEqual(png(self.root / f["file"]),(1280,800))
        self.assertEqual(json.loads(cue("inspect","latest","--json")),self.doc)
        self.assertIn("regression test",cue("inspect","latest","--brief","Bug"))
        self.assertIn("circle",cue("inspect","latest","--marks"))

    def test_frames(self):
        frames = Path(cue("frames",self.root,"--from","0:00","--to","8.5s","--count",5).splitlines()[-1])
        files = sorted(frames.glob("*.png"))
        self.assertEqual(len(files),5)
        self.assertNotEqual(files[0].read_bytes(),files[2].read_bytes())
        self.assertNotEqual(files[1].read_bytes(),files[3].read_bytes())
        self.assertEqual(png(files[2]),(1280,800))

    def test_zoom(self):
        for key,val in [("--mark",2),("--at","the confirmation"),("--at","4600ms")]:
            path = Path(cue("zoom",self.root,key,val).splitlines()[-1])
            self.assertGreater(png(path)[0],1400)

    def test_errors(self):
        for command in [
            ("zoom",self.root,"--mark",99),("zoom",self.root,"--at","no such phrase"),
            ("frames",self.root,"--from","5","--to","3"),("frames",self.root,"--count","10000"),
            ("export",self.root,"--out",self.movie),("record","--duration","-3"),
            ("demo","--out",self.root),("recover",self.root),("clean","--days","-10"),
            ("report",self.root,"--select","2,99","--out",self.d/"invalid.html")
        ]:
            self.assertIn("Cueframe:",cue(*command,ok=False))
        self.assertFalse((self.d/"invalid.html").exists())

    def test_retention_cycles(self):
        library=self.d/"retention"
        sample=library/"keep.scrawl"
        shutil.copytree(self.root,sample)
        path=sample/"scrawl.json"
        def age(days):
            doc=manifest(sample)
            doc["createdAtMs"]=int((time.time()-days*86400)*1000)
            path.write_text(json.dumps(doc))
            os.utime(path,(time.time()-172800,)*2)
        age(9)
        (sample/"zoom-100.png").write_bytes(b"example")
        (sample/"notes.txt").write_text("private")
        with patch.dict(os.environ,CUEFRAME_HOME=str(library)):
            cue("pin",sample)
            self.assertFalse(cue("clean","--days",7))
            cue("pin",sample,"--off")
            self.assertIn("media",cue("clean","--days",7,"--dry-run"))
            self.assertTrue((sample/"recording.mp4").exists())
            self.assertIn("media",cue("clean","--days",7))
            self.assertFalse((sample/"zoom-100.png").exists())
            self.assertTrue((sample/"notes.txt").exists())
            self.assertFalse(cue("clean","--days",7))
            self.assertEqual(len(list((library/".Trash").iterdir())),1)
            age(31)
            self.assertIn("bundle",cue("clean","--days",7))
            self.assertFalse(sample.exists())

    def test_pin(self):
        cue("pin",self.root)
        self.assertTrue((self.root/".pinned").exists())
        self.assertEqual(cue("clean","--days",7,"--dry-run"),"")
        cue("pin",self.root,"--off")
        self.assertFalse((self.root/".pinned").exists())

    def test_portable_report(self):
        dest = self.d/"shared.html"
        cue("report",self.root,"--select","4,2","--no-narration","--title","<bad>&test","--out",dest)
        html = dest.read_text()
        self.assertEqual(re.findall(r'<article id="f(\d+)"',html),["2","4"])
        self.assertIn("&lt;bad&gt;&amp;test",html)
        self.assertNotIn("Start on the sprint",html)
        self.assertNotIn("send twice",html)
        self.assertNotIn(str(self.root),html)
        self.assertNotIn("recording.mp4",html)
        images = re.findall('data:image/png;base64,([^"]+)',html)
        self.assertEqual(len(images),2)
        self.assertTrue(all(base64.b64decode(x).startswith(b"\x89PNG") for x in images))

    @unittest.skipUnless(shutil.which("ffmpeg"), "requires FFmpeg")
    def test_covers(self):
        output = self.d/"masked.html"
        cue("report",self.root,"--select","3","--cover","3,0.1,0.1,0.3,0.2","--out",output)
        data = base64.b64decode(re.search('data:image/png;base64,([^"]+)', output.read_text())[1])
        def sample(y):
            return subprocess.check_output(["ffmpeg","-loglevel","error","-i","pipe:0","-vf",f"crop=4:4:iw*0.2:ih*{y}","-pix_fmt","rgb24","-f","rawvideo","pipe:1"],input=data)
        self.assertFalse(any(sample(0.2)))
        output = self.d/"selected.png"
        cue("report",self.root,"--sheet","--select","3","--cover","3,0,0,1,1","--out",output)
        self.assertEqual(png(output),(720,580))
        data = output.read_bytes()
        self.assertFalse(any(sample(0.5)))
        data = base64.b64decode(re.search('data:image/png;base64,([^"]+)', (self.d/"masked.html").read_text())[1])
        self.assertTrue(any(sample(0.8)))
        for box in ["4,0,0,1,1","3,0,0,0,1","3,0.2,0.2,0.9,0.9","3,nan,0,1,1"]:
            cue("report",self.root,"--select","3","--cover",box,"--out",self.d/"invalid-cover.html",ok=False)
        self.assertFalse((self.d/"invalid-cover.html").exists())

    def test_local_hex(self):
        import wave
        target = self.d / "hex.scrawl"
        shutil.copytree(self.root, target)
        with wave.open(str(target/"audio.wav"),'wb') as wav:
            wav.setparams((1,2,16000,0,'NONE',''))
            wav.writeframes(b'\x00\x00'*16000)
        receipts = []
        class Local(BaseHTTPRequestHandler):
            def log_message(self,*args): pass
            def do_GET(self):
                if self.headers.get("Authorization") != "Bearer sample":
                    self.send_error(401)
                    return
                if self.path == "/models":
                    reply = [{"id":"bad","installed":True},{"id":"parakeet_v3","installed":True,"verified":True}]
                elif self.path == "/health":
                    reply = {"apiVersion":"2"}
                else:
                    receipts.append((self.path,self.rfile.read(int(self.headers["Content-Length"]))[:4]))
                    reply = {"transcript":"Testing local audio"}
                self.send_response(200)
                self.end_headers()
                self.wfile.write(json.dumps(reply).encode())
            do_POST = do_GET
        with HTTPServer(("127.0.0.1",0),Local) as srv, patch.dict(os.environ,HEX_APPLICATION_SUPPORT_DIR=str(self.d)):
            threading.Thread(target=srv.serve_forever,daemon=True).start()
            try:
                (self.d/"local-api.json").write_text(json.dumps({"apiVersion":"2","token":"sample","port":srv.server_port}))
                self.assertEqual(json.loads(cue("hex","status"))["model"],"parakeet_v3")
                cue("retranscribe",target,"--hex")
                self.assertEqual(manifest(target)["transcript"]["source"],"hex:parakeet_v3")
                self.assertEqual(receipts,[("/transcriptions?model=parakeet_v3&language=en",b"RIFF")])
            finally:
                srv.shutdown()


    def test_recovery(self):
        path = self.d/"recovered.scrawl"
        path.mkdir()
        shutil.copy(self.movie,path/"recording.mp4")
        cue("recover",path)
        self.assertTrue((path/"contact-sheet-full.png").exists())
        self.assertEqual(manifest(path)["durationMs"],9000)
        self.assertFalse((path/"unfinished.json").exists())

    def test_rebuild(self):
        dest = self.d/"rebuilt.scrawl"
        cue("reprocess",self.root,"--out",dest)
        self.assertEqual(self.doc["marks"],manifest(dest)["marks"])
        self.assertEqual(self.doc["keyframes"],manifest(dest)["keyframes"])

    def test_phone(self):
        log = self.d/"phone.json"
        log.write_text(json.dumps({
            "app":"Example","device":"iPad","screen":{"width":320,"height":200},
            "touches":[{"id":1,"t":1,"phase":"down","x":160,"y":100},
                       {"id":1,"t":1.2,"phase":"up","x":160,"y":101}],
            "events":[{"label":"Submit","t":2.5}],"markers":[4.2],
            "strokes":[{"t0":5,"t1":5.4,"points":[[100,100,5],[200,100,5.4]]}],
            "screens":[{"name":"Checkout","t":0}],"context":{"count":2}
        }))
        dest = self.d/"phone.scrawl"
        cue("import",self.movie,"--timeline",log,"--out",dest)
        doc = manifest(dest)
        self.assertEqual(doc["source"],"iphone")
        self.assertEqual(doc["events"][0]["x"],0.5)
        self.assertEqual(doc["context"]["count"],"2")
        self.assertEqual(doc["marks"][0]["shape"],"flag")
        self.assertIn("Checkout",cue("inspect",dest))
        if SC.exists():
            run(SC,"inspect",dest,"--marks")

    def test_unsafe(self):
        d = self.d/"broken.scrawl"
        d.mkdir()
        (d/"scrawl.json").write_text("not json")
        cue("inspect",d,ok=False)
        for path in ["../recording.mp4","/etc/hosts","link.mp4"]:
            (d/"scrawl.json").write_text(json.dumps(dict(self.doc,video=path)))
            if path == "link.mp4":
                (d/path).symlink_to(self.movie)
            self.assertIn("Unsafe",cue("zoom",d,"--mark","1",ok=False))

    @unittest.skipUnless(shutil.which("ffprobe"),"requires ffprobe")
    def test_export(self):
        for codec,options in [("h264",["--zoom"]),("hevc",["--hevc","--crop","0.1,0.1,0.8,0.8","--no-ink","--no-clicks"])]:
            movie = self.d/(codec+".mp4")
            stats=self.d/codec
            stats.mkdir()
            cue("export",self.root,"--size","640","--fps",12,"--out",movie,"--progress-folder",stats,*options)
            self.assertEqual(int((stats/"encoding.length").read_text()),9000)
            self.assertIn("progress=end",(stats/"encoding").read_text())
            self.assertIn("Cannot initialize",cue("export",self.root,"--out",self.d/"other.mp4","--progress-folder",stats,ok=False))
            stream = json.loads(run("ffprobe","-loglevel","error","-show_streams","-of","json",movie))["streams"][0]
            self.assertEqual(stream["codec_name"],codec)
            self.assertEqual(stream["width"],640)
            self.assertEqual(stream["nb_frames"],"108")

    @unittest.skipUnless(shutil.which("ffmpeg"),"requires ffmpeg")
    def test_audio(self):
        movie = self.d/"audio.mp4"
        run("ffmpeg","-loglevel","error","-i",self.movie,"-f","lavfi","-i","anullsrc=r=16000:cl=mono","-t","9","-vf","fps=10","-c:v","libx264","-preset","ultrafast","-c:a","aac",movie)
        wrapper = self.d/"transcriber"
        wrapper.write_text('#!/bin/sh\ntest -s "$1" || exit 2\necho \'{"text":"Local transcript","segments":[{"t0":100,"t1":200,"text":"Local transcript"}]}\'\n')
        wrapper.chmod(0o700)
        source = json.loads(run("ffprobe","-loglevel","error","-show_streams","-of","json",movie))["streams"]
        for stream in source: self.assertAlmostEqual(float(stream["duration"]),9,delta=0.05)
        dest = self.d/"audio.scrawl"
        cue("import",movie,"--no-transcribe","--out",dest)
        cue("retranscribe",dest,"--command",wrapper)
        self.assertGreater((dest/"audio.wav").stat().st_size,200000)
        self.assertIn("Local transcript",cue("inspect",dest))
        out = self.d/"audio-out.mp4"
        cue("export",dest,"--size",320,"--fps",8,"--out",out)
        streams = json.loads(run("ffprobe","-loglevel","error","-show_streams","-of","json",out))["streams"]
        audio = next(s for s in streams if s["codec_name"]=="aac")
        video = next(s for s in streams if s["codec_type"]=="video")
        self.assertLess(abs(float(audio["duration"])-float(video["duration"])),0.15)
        self.assertLess(abs(float(audio["start_time"])-float(video["start_time"])),0.15)

    @unittest.skipUnless(SC.exists(),"requires Scrawl 0.3.15")
    def test_interoperability(self):
        self.assertIn("pin",run(SC,"inspect",self.root,"--marks"))
        sample = self.d/"reference.scrawl"
        run(SC,"demo","--out",sample)
        self.assertIn("OpenCode",cue("inspect",sample))
        self.assertGreater(len(json.loads(cue("inspect",sample,"--marks"))),0)
        self.assertIn("Scrawl",cue("skill"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
