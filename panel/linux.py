import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from threading import Thread


def detach():
    """Fork before GTK connects to the display. The parent waits so the terminal sees startup errors."""
    done, started = os.pipe()
    child = os.fork()
    if child:
        os.close(started)
        if os.read(done, 1):
            sys.exit()
        sys.exit(os.waitstatus_to_exitcode(os.waitpid(child, 0)[1]))
    os.close(done)
    os.setsid()
    return started


if __name__ == "__main__":
    STARTED = detach()

# WebKitGTK aborts on NVIDIA when it shares GPU buffers.
os.environ.setdefault("WEBKIT_DISABLE_DMABUF_RENDERER", "1")
try:
    import gi
    gi.require_version("Gdk", "4.0")
    gi.require_version("Gtk", "4.0")
    gi.require_version("WebKit", "6.0")
    from gi.repository import Gdk, GLib, Gtk, WebKit
except (ImportError, ValueError):
    sys.exit("vial ui requires Python 3, PyGObject, GTK 4 and WebKitGTK 6.0.")

from tray import Tray, log

PAGE = Path(__file__).resolve().with_name("index.html").as_uri()
FRAMED = "document.documentElement.classList.add('framed')"
# Some Hyprland setups draw a title bar and a border around every window. The panel has its own.
HYPRLAND = """
local vial = { class = "^dev.mattmartinez.Vial$" }
hl.window_rule({ name = "vial", match = vial, float = true, border_size = 0, rounding = 18, no_blur = true, opacity = "1 override 1 override" })
if hl.plugin and hl.plugin.hyprbars then hl.window_rule({ name = "vial-frame", match = vial, ["hyprbars:no_bar"] = true }) end
"""


def open_shell(executable, name):
    if not re.fullmatch("[a-z0-9][a-z0-9_-]{0,31}", name):
        raise ValueError("Invalid profile name.")
    for binary, flag in [("xdg-terminal-exec", []), ("x-terminal-emulator", ["-e"]),
                         ("gnome-terminal", ["--"]), ("ghostty", ["-e"]),
                         ("kitty", []), ("alacritty", ["-e"]), ("xterm", ["-e"])]:
        if shutil.which(binary):
            subprocess.Popen([binary, *flag, executable, "ssh", name], start_new_session=True)
            return
    raise OSError(f"No terminal found. Run vial ssh {name}.")


def execute(executable, request, reply):
    output = error = ""
    try:
        args = json.loads(request)
        if not isinstance(args, list) or not all(isinstance(a, str) for a in args):
            raise ValueError("Invalid panel request.")
        if len(args) == 2 and args[0] == "ssh":
            open_shell(executable, args[1])
        else:
            result = subprocess.run([executable, "_panel", *args], capture_output=True,
                                    text=True, errors="replace")
            if result.returncode:
                error = result.stderr.strip()[-500:] or "Vial command failed."
            elif args == ["snapshot"]:
                output = result.stdout
    except (ValueError, OSError) as exc:
        error = str(exc)
    GLib.idle_add(reply, output, error)


def navigate(view, decision, kind):
    if kind == WebKit.PolicyDecisionType.NAVIGATION_ACTION:
        if decision.get_navigation_action().get_request().get_uri() == PAGE:
            return False
    elif kind == WebKit.PolicyDecisionType.RESPONSE:
        return False
    decision.ignore()
    return True


def create_window(app):
    view = WebKit.WebView()
    view.connect("decide-policy", navigate)
    manager = view.get_user_content_manager()

    def reply(output, error):
        payload = json.dumps([output, error])
        view.evaluate_javascript(f"window.receive(...{payload})", -1, None, None)

    def receive(manager, value):
        if view.get_uri() != PAGE or not value.is_string():
            return
        if value.to_string() == '["close"]':
            window.close()
        else:
            Thread(target=execute, args=(sys.argv[1], value.to_string(), reply), daemon=True).start()

    def visibility(window, _):
        state = json.dumps(window.get_visible())
        view.evaluate_javascript(f"window.setVisible({state})", -1, None, None)

    manager.connect("script-message-received::vial", receive)
    manager.register_script_message_handler("vial", None)
    manager.add_script(WebKit.UserScript.new(FRAMED, WebKit.UserContentInjectedFrames.TOP_FRAME,
                                             WebKit.UserScriptInjectionTime.START, None, None))
    view.set_background_color(Gdk.RGBA())
    view.load_uri(PAGE)
    view.set_size_request(396, 648)
    handle = Gtk.WindowHandle(valign=Gtk.Align.START, margin_end=80)
    handle.set_size_request(-1, 112)
    overlay = Gtk.Overlay(child=view)
    overlay.add_overlay(handle)
    # Tiling compositors float a window that has a fixed size.
    window = Gtk.ApplicationWindow(application=app, title="Vial", resizable=False, decorated=False)
    window.set_child(overlay)
    window.add_css_class("vial")
    show(window)
    window.connect("notify::visible", visibility)


def activate(app):
    windows = app.get_windows()
    if windows:
        show(windows[0])
    else:
        create_window(app)


def toggle(app):
    window = app.get_windows()[0]
    if window.get_visible():
        window.set_visible(False)
    else:
        show(window)


def style():
    provider = Gtk.CssProvider()
    provider.load_from_string("window.vial { background: none; }")
    Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), provider,
                                              Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)


def show(window):
    if "HYPRLAND_INSTANCE_SIGNATURE" in os.environ and shutil.which("hyprctl"):
        result = subprocess.run(["hyprctl", "eval", HYPRLAND], capture_output=True, text=True)
        if result.stdout.strip() != "ok":
            log(f"Hyprland refused the window rule: {result.stdout.strip() or result.stderr.strip()}")
    window.present()


def startup(app):
    def available(state):
        for window in app.get_windows():
            window.set_hide_on_close(state)

    style()
    connection = app.get_dbus_connection()
    if connection:
        menu = [("Open Vial", app.activate), ("Quit Vial", app.quit)]
        Tray(connection, lambda: toggle(app), menu, available)
    else:
        log("no tray icon without a D-Bus session")


def leave_terminal():
    """Release the waiting parent, then send later output to a log file."""
    os.write(STARTED, b"1")
    os.close(STARTED)
    folder = Path(GLib.get_user_state_dir()) / "vial"
    folder.mkdir(parents=True, exist_ok=True)
    with open(folder / "panel.log", "w") as output, open(os.devnull) as empty:
        os.dup2(empty.fileno(), 0)
        os.dup2(output.fileno(), 1)
        os.dup2(output.fileno(), 2)
    log("panel started")


if __name__ == "__main__":
    application = Gtk.Application(application_id="dev.mattmartinez.Vial")
    application.connect("startup", lambda app: leave_terminal())
    application.connect("startup", startup)
    application.connect("shutdown", lambda app: log("panel closed"))
    application.connect("activate", activate)
    sys.exit(application.run([sys.argv[0]]))
