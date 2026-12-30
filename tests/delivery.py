"""End-to-end local listener tests. No real agents, mic, clipboard or full screen."""
from contextlib import contextmanager
from http.client import HTTPConnection
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import os
import secrets
import socket
import struct
import subprocess
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
BIN = Path(os.environ.get("CUEFRAME_DIR", ROOT / "build")).resolve()
APP = BIN / "cueframe"
MAC = BIN / "cueframe-apple"
ORIGIN = "http://localhost:3100"
TOKEN = secrets.token_hex(24)
events = []


class Agent(BaseHTTPRequestHandler):
    def do_POST(self):
        events.append((self.path, json.loads(self.rfile.read(int(self.headers["Content-Length"])))))
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"{}")

    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'[{"id":"ses_local","directory":"/tmp/example"}]')

    def log_message(self,*args):
        pass


@contextmanager
def process(*args):
    child = subprocess.Popen(args, env=env, stdout=subprocess.DEVNULL)
    try:
        yield child
    finally:
        child.terminate()
        child.wait(timeout=10)


@contextmanager
def receiver(*args):
    with socket.socket() as sock:
        sock.bind(("127.0.0.1",0))
        port = sock.getsockname()[1]
    with process(APP,*args,"--port",str(port)) as proc:
        for _ in range(100):
            assert proc.poll() is None
            try:
                with socket.create_connection(("127.0.0.1",port),timeout=1) as probe:
                    probe.sendall(b"GET / HTTP/1.1\r\nHost: localhost\r\n\r\n")
                    break
            except ConnectionRefusedError:
                time.sleep(.03)
        yield port


def post(port,path,payload):
    client = HTTPConnection("127.0.0.1",port,timeout=20)
    try:
        client.request("POST",path,payload,{"Origin":ORIGIN,"Authorization":f"Bearer {TOKEN}"})
        reply = client.getresponse()
        assert reply.status == 200,reply.status
        return json.loads(reply.read())
    finally:
        client.close()


def cue(*args):
    return subprocess.check_output([APP,*args],env=env,timeout=60,text=True).strip()


def check():
    with receiver("serve","--session","ses_local") as port:
        log = b'{"app":"Delivery Test","markers":[1.0]}'
        payload = struct.pack(">I",len(log)) + log + (ROOT/"assets/invite.mp4").read_bytes()
        for _ in range(2):
            result = post(port,"/ingest",payload)
            assert result["delivered"] and result["state"]=="delivered",result
        assert len(events)==1 and events[0][0]=="/api/session/ses_local/prompt"
        assert events[0][1]["files"][0]["uri"].endswith("/contact-sheet.png")
        print("Two authorized uploads yielded one bundle and one mock prompt")
    with receiver("dev","--from-page","--origin",ORIGIN) as port:
        post(port,"/focus",b'{"session":"ses_page","tab":"a"}')
        state=json.loads(cue("route"))
        assert state["session"]=="ses_page" and not state["automatic"]
        post(port,"/blur",b'{"tab":"a"}')
        print("Page-nominated session remains review-only")
    if not MAC.exists() or subprocess.call([MAC,"locked"]) or subprocess.check_output([MAC,"doctor"]).strip()!=b"true":
        print("No authorized Mac test window")
        return
    with receiver("dev","--auto-send","--session","ses_local","--origin",ORIGIN) as port:
        for cancel in (True,False):
            marker=folder/f"window-{cancel}"
            with process(MAC,"fixture",marker):
                for _ in range(150):
                    if marker.exists(): break
                    time.sleep(.05)
                window=marker.read_text().strip()
                assert window.isdecimal()
                stop=threading.Event()
                def heartbeat():
                    while not stop.is_set():
                        post(port,"/focus",b'{"session":"ses_local","tab":"a"}')
                        stop.wait(.4)
                beat=threading.Thread(target=heartbeat,daemon=True)
                beat.start()
                try:
                    out=folder/f"trial-{cancel}.scrawl"
                    args=[APP,"record","--silent","--duration","3","--window",window,"--smart","--auto-send","--out",out]
                    with subprocess.Popen(args,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True) as proc:
                        if cancel:
                            for _ in range(300):
                                if out.exists(): break
                                time.sleep(.02)
                            (out/"cancel-send").touch()
                        result,err=proc.communicate(timeout=50)
                        assert proc.returncode==0,(result,err)
                    assert json.loads((out/"routing.json").read_text())["action"]=="send",((out/"routing.json").read_text(),err,cue("route"))
                    assert len(events)==(1 if cancel else 2),(events,err)
                    assert bool(json.loads((out/"scrawl.json").read_text()).get("destination"))!=cancel
                finally:
                    stop.set()
                    beat.join()
            print("Isolated live route", "cancelled" if cancel else "delivered to mock")


with tempfile.TemporaryDirectory(prefix="cue-delivery-") as tmp, ThreadingHTTPServer(("127.0.0.1",0),Agent) as agent:
    folder=Path(tmp)
    env=dict(os.environ,CUEFRAME_HOME=str(folder/"library"),CUEFRAME_INGEST_TOKEN=TOKEN,
             CUEFRAME_OPENCODE_PORT=str(agent.server_port),OPENCODE_PASSWORD="",
             CUEFRAME_ROUTING_DIR=str(folder/"routing"),CUEFRAME_OUTBOX=str(folder/"outbox"),
             CUEFRAME_AFTER_CAPTURE="")
    threading.Thread(target=agent.serve_forever,daemon=True).start()
    try:
        check()
    finally:
        agent.shutdown()
