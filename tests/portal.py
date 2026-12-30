"""A private D-Bus chooser fixture for libportal. The media stream is real."""
import json
import os
import socket
import subprocess
import time
import dbus
import dbus.service
import dbus.mainloop.glib
from gi.repository import GLib

ROOT = "/org/freedesktop/portal/desktop"
CAST = "org.freedesktop.portal.ScreenCast"
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.freedesktop.portal.Desktop", bus)

def handle(sender, kind, token):
    return dbus.ObjectPath(f"{ROOT}/{kind}/{sender[1:].replace('.', '_')}/{token}")

class Request(dbus.service.Object):
    def reply(self, data, code):
        signal=dbus.lowlevel.SignalMessage(self._object_path,"org.freedesktop.portal.Request","Response")
        signal.set_destination(self.sender)
        signal.append(code,data,signature="ua{sv}")
        bus.send_message(signal)
        self.remove_from_connection()
        return False

def respond(sender, options, body):
    path = handle(sender, "request", options["handle_token"])
    req = Request(bus, path)
    req.sender=sender
    if os.path.exists("hold") and "streams" in body:
        open("waiting", "w").close()
        return path
    GLib.timeout_add(60, req.reply, body, 1 if os.path.exists("deny") else 0)
    return path

class Desktop(dbus.service.Object):
    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ss", out_signature="v")
    def Get(self, iface, prop):
        return dbus.UInt32(4 if prop == "version" else 3)

    @dbus.service.method(CAST, in_signature="a{sv}", out_signature="o", sender_keyword="sender")
    def CreateSession(self, options, sender=None):
        path = handle(sender, "session", options["session_handle_token"])
        return respond(sender, options, {"session_handle": dbus.String(path)})

    @dbus.service.method(CAST, in_signature="oa{sv}", out_signature="o", sender_keyword="sender")
    def SelectSources(self, session, options, sender=None):
        assert int(options["types"]) in (1, 2)
        return respond(sender, options, {})

    @dbus.service.method(CAST, in_signature="osa{sv}", out_signature="o", sender_keyword="sender")
    def Start(self, session, parent, options, sender=None):
        streams = dbus.Array([(dbus.UInt32(node), dbus.Dictionary({}, signature="sv"))], signature="(ua{sv})")
        return respond(sender, options, {"streams": streams})

    @dbus.service.method(CAST, in_signature="oa{sv}", out_signature="h")
    def OpenPipeWireRemote(self, session, options):
        with socket.socket(socket.AF_UNIX) as s:
            s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], "pipewire-0"))
            return dbus.types.UnixFd(s.fileno())

for _ in range(60):
    nodes = json.loads(subprocess.check_output(["pw-dump"]))
    node = next((n["id"] for n in nodes if n.get("info", {}).get("props", {}).get("node.name")=="cueframetest"), None)
    if node is not None:
        break
    time.sleep(.1)
assert node is not None
desktop = Desktop(name, ROOT)
open("ready", "w").close()
GLib.MainLoop().run()
