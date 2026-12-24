import json
import re
import shutil
import subprocess
import sys
from pathlib import Path
from threading import Thread

try:
    import gi
    gi.require_version("Gtk", "4.0")
    gi.require_version("WebKit", "6.0")
    from gi.repository import GLib, Gtk, WebKit
except (ImportError, ValueError):
    sys.exit("vial ui requires Python 3, PyGObject, GTK 4 and WebKitGTK 6.0.")

PAGE = Path(__file__).resolve().with_name("index.html").as_uri()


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


def activate(app):
    view = WebKit.WebView()
    view.connect("decide-policy", navigate)
    manager = view.get_user_content_manager()

    def reply(output, error):
        payload = json.dumps([output, error])
        view.evaluate_javascript(f"window.receive(...{payload})", -1, None, None)

    def receive(manager, value):
        if view.get_uri() == PAGE and value.is_string():
            Thread(target=execute, args=(sys.argv[1], value.to_string(), reply), daemon=True).start()

    manager.connect("script-message-received::vial", receive)
    manager.register_script_message_handler("vial", None)
    view.load_uri(PAGE)
    window = Gtk.ApplicationWindow(application=app, title="Vial")
    window.set_default_size(396, 648)
    window.set_child(view)
    window.present()


if __name__ == "__main__":
    application = Gtk.Application(application_id="dev.mattmartinez.Vial")
    application.connect("activate", activate)
    sys.exit(application.run([sys.argv[0]]))
