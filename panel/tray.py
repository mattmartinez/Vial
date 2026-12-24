import sys
from pathlib import Path

from gi.repository import Gio, GLib

WATCHER = "org.kde.StatusNotifierWatcher"
ITEM = "/StatusNotifierItem"
MENU = "/StatusNotifierItem/Menu"
ITEM_INTERFACE, MENU_INTERFACE = Gio.DBusNodeInfo.new_for_xml("""
<node>
  <interface name="org.kde.StatusNotifierItem">
    <property name="Category" type="s" access="read"/>
    <property name="Id" type="s" access="read"/>
    <property name="Title" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="IconName" type="s" access="read"/>
    <property name="IconThemePath" type="s" access="read"/>
    <property name="ItemIsMenu" type="b" access="read"/>
    <property name="Menu" type="o" access="read"/>
    <method name="Activate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <method name="SecondaryActivate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <method name="ContextMenu"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <method name="Scroll"><arg type="i" direction="in"/><arg type="s" direction="in"/></method>
  </interface>
  <interface name="com.canonical.dbusmenu">
    <property name="Version" type="u" access="read"/>
    <property name="TextDirection" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="IconThemePath" type="as" access="read"/>
    <method name="GetLayout">
      <arg type="i" direction="in"/><arg type="i" direction="in"/><arg type="as" direction="in"/>
      <arg type="u" direction="out"/><arg type="(ia{sv}av)" direction="out"/>
    </method>
    <method name="GetGroupProperties">
      <arg type="ai" direction="in"/><arg type="as" direction="in"/><arg type="a(ia{sv})" direction="out"/>
    </method>
    <method name="GetProperty">
      <arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/>
    </method>
    <method name="Event">
      <arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="in"/><arg type="u" direction="in"/>
    </method>
    <method name="EventGroup"><arg type="a(isvu)" direction="in"/><arg type="ai" direction="out"/></method>
    <method name="AboutToShow"><arg type="i" direction="in"/><arg type="b" direction="out"/></method>
    <method name="AboutToShowGroup">
      <arg type="ai" direction="in"/><arg type="ai" direction="out"/><arg type="ai" direction="out"/>
    </method>
    <signal name="LayoutUpdated"><arg type="u"/><arg type="i"/></signal>
  </interface>
</node>""").interfaces
PROPERTIES = {
    ITEM: {
        "Category": GLib.Variant("s", "ApplicationStatus"),
        "Id": GLib.Variant("s", "vial"),
        "Title": GLib.Variant("s", "Vial"),
        "Status": GLib.Variant("s", "Active"),
        "IconName": GLib.Variant("s", "vial-symbolic"),
        "IconThemePath": GLib.Variant("s", str(Path(__file__).resolve().parent)),
        "ItemIsMenu": GLib.Variant("b", False),
        "Menu": GLib.Variant("o", MENU),
    },
    MENU: {
        "Version": GLib.Variant("u", 3),
        "TextDirection": GLib.Variant("s", "ltr"),
        "Status": GLib.Variant("s", "normal"),
        "IconThemePath": GLib.Variant("as", []),
    },
}


def log(text):
    print(f"vial: {text}", file=sys.stderr, flush=True)


class Tray:
    """A StatusNotifierItem with a D-Bus menu, the pair every Linux tray host reads."""

    def __init__(self, connection, toggle, menu, available):
        self.toggle = toggle
        self.menu = menu
        self.available = available
        for path, interface in ((ITEM, ITEM_INTERFACE), (MENU, MENU_INTERFACE)):
            connection.register_object(path, interface, self.call, self.read, None)
        Gio.bus_watch_name_on_connection(connection, WATCHER, Gio.BusNameWatcherFlags.NONE,
                                         self.appeared, self.vanished)

    def appeared(self, connection, name, owner):
        connection.call(WATCHER, "/StatusNotifierWatcher", WATCHER, "RegisterStatusNotifierItem",
                        GLib.Variant("(s)", (connection.get_unique_name(),)), None,
                        Gio.DBusCallFlags.NONE, -1, None, self.registered)

    def registered(self, connection, result):
        try:
            connection.call_finish(result)
        except GLib.Error as exc:
            log(f"the tray refused the icon: {exc.message}")
            return
        log("tray icon ready")
        self.available(True)

    def vanished(self, connection, name):
        log("no tray is running")
        self.available(False)

    def read(self, connection, sender, path, interface, name):
        return PROPERTIES[path][name]

    def call(self, connection, sender, path, interface, method, parameters, invocation):
        args = parameters.unpack()
        reply = None
        if method in ("Activate", "SecondaryActivate"):
            self.toggle()
        elif method == "GetLayout":
            reply = GLib.Variant("(u(ia{sv}av))", (1, self.layout(args[0])))
        elif method == "GetGroupProperties":
            ids = args[0] or range(len(self.menu) + 1)
            reply = GLib.Variant("(a(ia{sv}))", ([(i, self.entry(i)) for i in ids],))
        elif method == "GetProperty":
            reply = GLib.Variant("(v)", (self.entry(args[0]).get(args[1], GLib.Variant("s", "")),))
        elif method == "Event":
            self.event(*args)
        elif method == "EventGroup":
            for event in args[0]:
                self.event(*event)
            reply = GLib.Variant("(ai)", ([],))
        elif method == "AboutToShow":
            reply = GLib.Variant("(b)", (False,))
        elif method == "AboutToShowGroup":
            reply = GLib.Variant("(aiai)", ([], []))
        invocation.return_value(reply)

    def entry(self, number):
        if number == 0:
            return {"children-display": GLib.Variant("s", "submenu")}
        if number <= len(self.menu):
            return {"label": GLib.Variant("s", self.menu[number - 1][0])}
        return {}

    def layout(self, parent):
        children = []
        if parent == 0:
            children = [GLib.Variant("(ia{sv}av)", (i, self.entry(i), []))
                        for i in range(1, len(self.menu) + 1)]
        return parent, self.entry(parent), children

    def event(self, number, kind, data, timestamp):
        if kind == "clicked" and 0 < number <= len(self.menu):
            self.menu[number - 1][1]()
