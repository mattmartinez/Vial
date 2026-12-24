"""Drive Serum in WebKit with a temporary command that cannot change real profiles."""

import os
import sys
import tempfile
from pathlib import Path

os.environ.update(GDK_BACKEND="x11", WEBKIT_DISABLE_DMABUF_RENDERER="1")
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "panel"))
import linux as panel
from gi.repository import GLib, Gtk


def test_window(app):
    panel.activate(app)
    view = app.get_active_window().get_child()
    steps = iter([
        ("document.querySelector('#first')", "document.querySelector('#first').click()"),
        ("document.querySelector('dialog').open", "document.querySelector('form').requestSubmit()"),
        ("document.querySelector('.bottle')", """
            if (!document.body.innerText.includes('50% RAM') ||
                !document.body.innerText.includes(':8080') ||
                document.querySelector('#details img')) throw Error('Invalid snapshot');
            document.querySelector('#container-0').click()
        """),
        ("document.body.innerText.includes('test failure')", ""),
    ])

    def advance():
        step = next(steps, None)
        if step is None:
            app.done = True
            app.quit()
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

    GLib.timeout_add(100, advance)
    GLib.timeout_add_seconds(20, app.quit)


with tempfile.TemporaryDirectory() as tmp:
    command = Path(tmp) / "vial"
    command.write_text("""#!/bin/sh
cd "$(dirname "$0")"
case "$*" in
    "_panel snapshot")
        if test -f created; then
            echo '[{"name":"default","state":"Running","arch":"arm64","memory":4096,"used":2048,"cpu":12,"disk":10240,"storage":1024,"sampled":true,"containers":[{"name":"<img>","id":"abcdef012345","state":"running","ports":"127.0.0.1:8080->80/tcp"}]}]'
        else
            echo '[]'
        fi ;;
    "_panel create default 4 8 60") touch created ;;
    "_panel container-stop default abcdef012345") echo 'test failure' >&2; exit 1 ;;
    *) echo "unexpected request $*" >&2; exit 2 ;;
esac
""")
    command.chmod(0o700)
    sys.argv = [sys.argv[0], str(command)]
    app = Gtk.Application()
    app.done = False
    app.connect("activate", test_window)
    app.run([sys.argv[0]])
    if not app.done:
        sys.exit("Serum did not complete the expected sequence")
    print("ok: WebKit panel")
