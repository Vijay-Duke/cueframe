"""Private desktop portal fixture for the shortcut and one-shot paste clients."""
import os
from pathlib import Path
import dbus
import dbus.service
import dbus.mainloop.glib
from gi.repository import GLib

ROOT="/org/freedesktop/portal/desktop"
KEYS="org.freedesktop.portal.GlobalShortcuts"
REMOTE="org.freedesktop.portal.RemoteDesktop"
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus=dbus.SessionBus()
name=dbus.service.BusName("org.freedesktop.portal.Desktop",bus)
def path(sender,kind):
    return dbus.ObjectPath(f"{ROOT}/{kind}/{sender[1:].replace('.','_')}/cueframe")
def reply(sender,options,values):
    obj=path(sender,"request")
    assert options["handle_token"]=="cueframe"
    def send():
        signal=dbus.lowlevel.SignalMessage(obj,"org.freedesktop.portal.Request","Response")
        signal.set_destination(sender)
        signal.append(1 if Path("deny").exists() else 0,values,signature="ua{sv}")
        bus.send_message(signal)
        return False
    GLib.timeout_add(40,send)
    return obj

class Session(dbus.service.Object):
    @dbus.service.method("org.freedesktop.portal.Session",in_signature="",out_signature="")
    def Close(self):
        self.remove_from_connection()
        Path("closed").touch()

class Desktop(dbus.service.Object):
    @dbus.service.method(KEYS,in_signature="a{sv}",out_signature="o",sender_keyword="sender")
    def CreateSession(self,opts,sender=None):
        assert opts["session_handle_token"]=="cueframe"
        self.session=Session(bus,path(sender,"session"))
        return reply(sender,opts,{"session_handle":path(sender,"session")})

    @dbus.service.method(KEYS,in_signature="oa(sa{sv})sa{sv}",out_signature="o",sender_keyword="sender")
    def BindShortcuts(self,session,bindings,window,opts,sender=None):
        assert session==path(sender,"session")
        assert [key for key,_ in bindings]==["record","paste","quick","ink","mark"]
        assert all("preferred_trigger" in b and "description" in b for _,b in bindings)
        if Path("deny-bind").exists():
            Path("deny").touch()
            return reply(sender,opts,{})
        def poll():
            if Path("trigger").exists():
                key=Path("trigger").read_text()
                Path("trigger").unlink()
                signal=dbus.lowlevel.SignalMessage(ROOT,KEYS,"Activated")
                signal.set_destination(sender)
                signal.append(session,key,100,{},signature="osta{sv}")
                bus.send_message(signal)
            return True
        GLib.timeout_add(35,poll)
        return reply(sender,opts,{"shortcuts":bindings})

    @dbus.service.method(REMOTE,in_signature="oa{sv}",out_signature="o",sender_keyword="sender")
    def SelectDevices(self,session,opts,sender=None):
        assert opts["types"]==1 and session==path(sender,"session")
        return reply(sender,opts,{})

    @dbus.service.method(REMOTE,in_signature="osa{sv}",out_signature="o",sender_keyword="sender")
    def Start(self,session,parent,opts,sender=None):
        assert session==path(sender,"session")
        return reply(sender,opts,{"devices":dbus.UInt32(1)})

    @dbus.service.method(REMOTE,in_signature="oa{sv}iu",out_signature="",sender_keyword="sender")
    def NotifyKeyboardKeysym(self,session,opts,key,state,sender=None):
        assert session==path(sender,"session")
        with open("keys","a") as file:
            print(key,state,file=file)

class Remote(dbus.service.Object):
    @dbus.service.method(REMOTE,in_signature="a{sv}",out_signature="o",sender_keyword="sender")
    def CreateSession(self,opts,sender=None):
        return reply(sender,opts,{"session_handle":dbus.String(path(sender,"session"))})

class Both(Desktop,Remote):
    pass

desktop=Both(bus,ROOT)
Path("ready").touch()
GLib.MainLoop().run()
