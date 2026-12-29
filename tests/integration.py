"""Local fixtures only. Never post to a session or open the user's recordings."""
import base64
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

HERE = Path(__file__).resolve().parents[1]
APP = HERE / "build/cueframe"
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
            cue("export",self.root,"--size","640","--fps",12,"--out",movie,*options)
            stream = json.loads(run("ffprobe","-loglevel","error","-show_streams","-of","json",movie))["streams"][0]
            self.assertEqual(stream["codec_name"],codec)
            self.assertEqual(stream["width"],640)
            self.assertEqual(stream["nb_frames"],"108")

    @unittest.skipUnless(shutil.which("ffmpeg"),"requires ffmpeg")
    def test_audio(self):
        movie = self.d/"audio.mp4"
        run("ffmpeg","-loglevel","error","-i",self.movie,"-f","lavfi","-i","anullsrc=r=16000:cl=mono","-t","9","-c:v","copy","-c:a","aac",movie)
        wrapper = self.d/"transcriber"
        wrapper.write_text('#!/bin/sh\ntest -s "$1" || exit 2\necho \'{"text":"Local transcript","segments":[{"t0":100,"t1":200,"text":"Local transcript"}]}\'\n')
        wrapper.chmod(0o700)
        dest = self.d/"audio.scrawl"
        cue("import",movie,"--no-transcribe","--out",dest)
        cue("retranscribe",dest,"--command",wrapper)
        self.assertGreater((dest/"audio.wav").stat().st_size,200000)
        self.assertIn("Local transcript",cue("inspect",dest))
        out = self.d/"audio-out.mp4"
        cue("export",dest,"--size",320,"--fps",8,"--out",out)
        self.assertIn("aac",run("ffprobe","-loglevel","error","-show_streams",out))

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
