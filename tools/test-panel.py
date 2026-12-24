"""Drive the web panel in WebKit with a temporary command that cannot change real profiles.

macOS shows these web files. This test needs no Mac.
"""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from threading import Thread

os.environ.update(GDK_BACKEND="x11", WEBKIT_DISABLE_DMABUF_RENDERER="1")
import gi

gi.require_version("Gtk", "4.0")
gi.require_version("WebKit", "6.0")
from gi.repository import GLib, Gtk, WebKit

PAGE = (Path(__file__).resolve().parents[1] / "panel/index.html").as_uri()
# Each step waits until its condition holds, then runs its action.
STEPS = [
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
]
COMMAND = """#!/bin/sh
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
"""


def run(command):
    """Answer the page the way the macOS popover does. Return the reason of a failure."""
    loop = GLib.MainLoop()
    failure = [None]
    view = WebKit.WebView()
    manager = view.get_user_content_manager()

    def stop(reason):
        failure[0] = reason
        loop.quit()

    def reply(output, error):
        view.evaluate_javascript(f"window.receive(...{json.dumps([output, error])})", -1, None, None)

    def execute(args):
        result = subprocess.run([command, "_panel", *args], capture_output=True, text=True)
        GLib.idle_add(reply, result.stdout, result.stderr.strip())

    def receive(manager, value):
        Thread(target=execute, args=(json.loads(value.to_string()),), daemon=True).start()

    def advance(number):
        if number == len(STEPS):
            loop.quit()
            return
        condition, action = STEPS[number]
        script = f"(() => {{ if (!({condition})) return false; {action}; return true; }})()"

        def evaluate():
            view.evaluate_javascript(script, -1, None, None, None, result)

        def result(view, task):
            try:
                if view.evaluate_javascript_finish(task).to_boolean():
                    advance(number + 1)
                else:
                    GLib.timeout_add(100, evaluate)
            except GLib.Error as exc:
                stop(f"step {number + 1}: {exc.message}")

        evaluate()

    manager.connect("script-message-received::vial", receive)
    manager.register_script_message_handler("vial", None)
    view.load_uri(PAGE)
    view.set_size_request(396, 648)
    Gtk.Window(child=view, resizable=False, decorated=False).present()
    GLib.timeout_add(100, advance, 0)
    GLib.timeout_add_seconds(20, stop, "the panel did not reach the expected state in 20 seconds")
    loop.run()
    return failure[0]


Gtk.init()
with tempfile.TemporaryDirectory() as folder:
    fake = Path(folder) / "vial"
    fake.write_text(COMMAND)
    fake.chmod(0o700)
    reason = run(str(fake))
if reason:
    sys.exit(f"WebKit panel: {reason}")
print("ok: WebKit panel")
