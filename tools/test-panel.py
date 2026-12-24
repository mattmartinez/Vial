"""Drive Serum in WebKit with a temporary command that cannot change real profiles."""

import os
import sys
import tempfile
from pathlib import Path
from queue import Queue
from threading import Thread

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "panel"))
from gi.repository import Gio, GLib

# GTK joins the session bus on import. Point it at a private one so the test icon stays off the desktop.
# Starting that bus clears DISPLAY.
BUS = Gio.TestDBus()
BUS.up()
os.environ.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
os.environ.update(DISPLAY=os.environ["DISPLAY"], GDK_BACKEND="x11")
import linux as panel
import tray
from gi.repository import Gtk


class Host:
    """Stand in for the desktop bar on a private bus."""

    def __init__(self, address):
        self.items = Queue()
        flags = Gio.DBusConnectionFlags
        self.bus = Gio.DBusConnection.new_for_address_sync(
            address, flags.AUTHENTICATION_CLIENT | flags.MESSAGE_BUS_CONNECTION, None, None)
        watcher = Gio.DBusNodeInfo.new_for_xml(f"""<node><interface name="{tray.WATCHER}">
            <method name="RegisterStatusNotifierItem"><arg type="s" direction="in"/></method>
            </interface></node>""").interfaces[0]
        self.bus.register_object("/StatusNotifierWatcher", watcher, self.register, None, None)

    def register(self, bus, sender, path, interface, method, parameters, invocation):
        self.items.put(parameters.unpack()[0])
        invocation.return_value(None)

    def name(self, method, *flags):
        args = GLib.Variant("(su)" if flags else "(s)", (tray.WATCHER, *flags))
        self.bus.call_sync("org.freedesktop.DBus", "/", "org.freedesktop.DBus", method, args, None, 0, 5000, None)

    def call(self, path, interface, method, kinds="()", *args):
        return self.bus.call_sync(self.item, path, interface, method, GLib.Variant(kinds, args),
                                  None, 0, 5000, None).unpack()

    def attach(self):
        self.name("RequestName", 0)
        self.item = self.items.get(timeout=5)


def on_main(action):
    result = Queue()
    GLib.idle_add(lambda: result.put(action()))
    return result.get(timeout=5)


def eventually(condition):
    for _ in range(50):
        if on_main(condition):
            return
        GLib.usleep(100_000)
    raise AssertionError("The panel did not reach the expected state")


def test_tray(app, window, host):
    item, menu = "org.kde.StatusNotifierItem", "com.canonical.dbusmenu"

    def click():
        host.call(tray.ITEM, item, "Activate", "(ii)", 0, 0)

    def choose(number):
        host.call(tray.MENU, menu, "Event", "(isvu)", number, "clicked", GLib.Variant("i", 0), 0)

    host.attach()
    eventually(window.get_hide_on_close)
    icon = host.call(tray.ITEM, "org.freedesktop.DBus.Properties", "GetAll", "(s)", item)[0]
    assert Path(icon["IconThemePath"], icon["IconName"] + ".svg").is_file()
    click()
    assert not on_main(window.get_visible)
    click()
    assert on_main(window.get_visible)
    view = window.get_child().get_child()
    on_main(lambda: view.evaluate_javascript("document.querySelector('#close').click()", -1, None, None))
    eventually(lambda: not window.get_visible())
    _, (_, _, entries) = host.call(tray.MENU, menu, "GetLayout", "(iias)", 0, -1, [])
    assert [entry[1]["label"] for entry in entries] == ["Open Vial", "Quit Vial"]
    choose(1)
    eventually(window.get_visible)
    host.name("ReleaseName")
    eventually(lambda: not window.get_hide_on_close())
    host.attach()
    eventually(window.get_hide_on_close)
    app.done = True
    choose(2)


def check_tray(app, window, host):
    try:
        test_tray(app, window, host)
    except BaseException:
        GLib.idle_add(app.quit)
        raise


def test_window(app, host):
    panel.activate(app)
    window = app.get_active_window()
    view = window.get_child().get_child()
    steps = iter([
        ("document.querySelector('#first')", "document.querySelector('#first').click()"),
        ("document.querySelector('dialog').open", "document.querySelector('form').requestSubmit()"),
        ("document.querySelector('.bottle')", """
            if (!document.body.innerText.includes('50% RAM') ||
                !document.body.innerText.includes(':8080') ||
                document.querySelector('.vein').title !== '7% CPU · 64 MiB' ||
                document.querySelector('#details img')) throw Error('Invalid snapshot');
        """),
        ("document.querySelector('canvas').getContext('2d').getImageData(58, 200, 1, 1).data[3] === 255",
         "document.querySelector('#container-0').click()"),
        ("document.body.innerText.includes('test failure')", "document.querySelector('#power').click()"),
        ("document.querySelector('#rack.many')", """
            const titles = Array.from(document.querySelectorAll('.bottle'), vial => vial.title);
            if (titles.join() !== 'web · 25% RAM,default · Stopped,docs · Stopped,lab · Stopped' ||
                document.querySelector('[aria-pressed=true]').title !== titles[1]) throw Error(titles.join());
        """),
    ])

    def advance():
        step = next(steps, None)
        if step is None:
            Thread(target=check_tray, args=(app, window, host), daemon=True).start()
            return
        condition, action = step
        script = f"(() => {{ if (!({condition})) return false; {action}; return true; }})()"

        def evaluate():
            view.evaluate_javascript(script, -1, None, None, None, result)

        def result(view, task):
            try:
                if view.evaluate_javascript_finish(task).to_boolean():
                    advance()
                else:
                    GLib.timeout_add(100, evaluate)
            except GLib.Error as exc:
                print(exc, file=sys.stderr)
                app.quit()

        evaluate()

    def expire():
        app.done = False
        app.quit()

    GLib.timeout_add(100, advance)
    GLib.timeout_add_seconds(20, expire)


with tempfile.TemporaryDirectory() as tmp:
    command = Path(tmp) / "vial"
    command.write_text("""#!/bin/sh
cd "$(dirname "$0")"
case "$*" in
    "_panel snapshot")
        if test -f crowd; then
            cat crowd
        elif test -f created; then
            echo '[{"name":"default","state":"Running","arch":"arm64","memory":4096,"used":2048,"cpu":12,"disk":10240,"storage":1024,"sampled":true,"containers":[{"name":"<img>","id":"abcdef012345","state":"running","ports":"127.0.0.1:8080->80/tcp","cpu":7,"used":64}]}]'
        else
            echo '[]'
        fi ;;
    "_panel create default 4 8 60") touch created ;;
    "_panel stop default")
        for name in default docs lab; do
            printf '%s{"name":"%s","state":"Stopped","memory":4096,"disk":10240,"containers":[]}' "${comma:-[}" "$name"
            comma=,
        done > crowd
        echo ',{"name":"web","state":"Running","memory":4096,"used":1024,"cpu":3,"disk":10240,"storage":1024,"sampled":true,"containers":[]}]' >> crowd ;;
    "_panel container-stop default abcdef012345") echo 'test failure' >&2; exit 1 ;;
    *) echo "unexpected request $*" >&2; exit 2 ;;
esac
""")
    command.chmod(0o700)
    sys.argv = [sys.argv[0], str(command)]
    app = Gtk.Application(application_id="dev.mattmartinez.VialTest")
    app.done = False
    app.connect("startup", panel.startup)
    app.connect("activate", test_window, Host(BUS.get_bus_address()))
    app.run([sys.argv[0]])
    BUS.stop()
    if not app.done:
        sys.exit("Serum did not complete the expected sequence")
    print("ok: WebKit panel and tray icon")
