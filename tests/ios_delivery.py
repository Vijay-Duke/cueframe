"""Exercise the released iOS outbox against an isolated HTTPS endpoint.

Requires Xcode, a compatible iOS simulator runtime, OpenSSL 3+ and Apple silicon.
Only a newly created, disposable simulator receives the temporary test CA.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import hashlib
import os
import secrets
import shutil
import ssl
import subprocess
import sys
import tempfile
import threading
import time

root=Path(__file__).resolve().parents[1]
kit=Path(sys.argv[1]).resolve()/"ios-arm64-simulator"
runtime=os.getenv("CUEFRAME_TEST_RUNTIME","com.apple.CoreSimulator.SimRuntime.iOS-26-4")
model=os.getenv("CUEFRAME_TEST_PHONE","com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro")
received=[]
token=secrets.token_hex(32)

class Receiver(BaseHTTPRequestHandler):
    def log_message(self,*args): pass

    def do_POST(self):
        length=int(self.headers.get("Content-Length","0"))
        if self.path!="/ingest" or self.headers.get("Authorization")!="Bearer "+token or \
                self.headers.get("Content-Type")!="application/octet-stream" or not 0<length<4000000:
            self.send_error(403)
            return
        digest=hashlib.sha256(self.rfile.read(length)).hexdigest()
        received.append((digest,time.monotonic()))
        self.send_response(503 if len(received)==1 else 201)
        self.send_header("Content-Length","0")
        self.end_headers()

with tempfile.TemporaryDirectory(prefix="cue-https-") as directory:
    folder=Path(directory)
    def run(*args,timeout=90):
        return subprocess.check_output(args,cwd=folder,timeout=timeout,text=True).strip()

    def sim(*args,timeout=90):
        return run("xcrun","simctl",*args,timeout=timeout)

    run("openssl","req","-x509","-newkey","rsa:2048","-nodes","-days","1","-subj","/CN=Cueframe test CA",
        "-addext","basicConstraints=critical,CA:TRUE","-addext","keyUsage=critical,keyCertSign,cRLSign",
        "-keyout","ca.key","-out","ca.crt")
    run("openssl","req","-new","-newkey","rsa:2048","-nodes","-subj","/CN=localhost",
        "-keyout","service.key","-out","service.csr")
    (folder/"ext").write_text("subjectAltName=IP:127.0.0.1,DNS:localhost\nbasicConstraints=CA:FALSE\nextendedKeyUsage=serverAuth\n")
    run("openssl","x509","-req","-in","service.csr","-days","1","-CA","ca.crt","-CAkey","ca.key",
        "-CAcreateserial","-extfile","ext","-out","service.crt")
    shutil.copy(root/"assets/invite.mp4",folder/"take.mp4")
    (folder/"client.c").write_text(r'''
#include "CueframeKit.h"
#include <assert.h>
#include <CoreFoundation/CoreFoundation.h>
#include <unistd.h>
int main(int argc, char **argv) {
    assert(argc == 5);
    assert(!cue_delivery(argv[1],"http://127.0.0.1/",argv[3]));
    assert(!cue_delivery(argv[1],"https://user:password@localhost/",argv[3]));
    assert(!cue_delivery(argv[1],argv[2],"short"));
    assert(cue_delivery(argv[1],argv[2],argv[3]));
    assert(!cue_delivery(argv[1],argv[2],argv[3]));
    for (int i=0; i<550 && access(argv[4],F_OK)==0; i++)
        CFRunLoopRunInMode(kCFRunLoopDefaultMode,.1,false);
    cue_delivery_off();
    return access(argv[4],F_OK)==0 ? 3 : 0;
}
''')
    (folder/"prepare.c").write_text(r"""
#include "CueframeKit.h"
#include <assert.h>
int main(int argc, char **argv) {
    assert(argc==2 && cue_timeline(argv[1],"Delivery fixture",320,640));
    cue_note(3,"","Send");
    assert(cue_commit() && cue_pack(argv[1]));
    return 0;
}
""")
    for name,src in [("prepare","prepare.c"),("client","client.c")]:
        run("xcrun","-sdk","iphonesimulator","clang","-target","arm64-apple-ios26.0-simulator",
            "-I",kit/"Headers",src,kit/"libCueframeKit.a","-framework","Foundation","-framework",
            "CoreFoundation","-framework","ReplayKit","-framework","UIKit","-lobjc","-o",name)
    udid=sim("create",f"Cueframe local HTTPS test {os.getpid()}",model,runtime)
    assert len(udid)==36
    try:
        sim("boot",udid)
        sim("bootstatus",udid,timeout=480)
        sim("keychain",udid,"add-root-cert",folder/"ca.crt")
        sim("spawn",udid,folder/"prepare",folder/"take",timeout=240)
        pending=folder/"take.pending"
        digest=hashlib.sha256(pending.read_bytes()).hexdigest()
        print("Prepared pending fixture",flush=True)
        tls=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(folder/"service.crt",folder/"service.key")
        with ThreadingHTTPServer(("127.0.0.1",0),Receiver) as server:
            server.socket=tls.wrap_socket(server.socket,server_side=True)
            thread=threading.Thread(target=server.serve_forever,daemon=True)
            thread.start()
            try:
                sim("spawn",udid,folder/"client",folder,f"https://127.0.0.1:{server.server_port}/ingest",token,pending)
            finally:
                server.shutdown()
                thread.join()
                print("Requests received",len(received))
        assert [d for d,_ in received]==[digest,digest] and not pending.exists()
        delay=received[1][1]-received[0][1]
        assert 12 < delay < 46,delay
        print(f"HTTPS bearer, 503 retry in {delay:.1f}s, byte identity, 201 cleanup passed")
        subprocess.run(["bash",root/"tests/ios_host.sh",kit.parent],check=True,timeout=300,
                       env=dict(os.environ,CUEFRAME_DISPOSABLE_SIMULATOR=udid))
    finally:
        try:
            sim("shutdown",udid)
        finally:
            sim("delete",udid)
