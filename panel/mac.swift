import AppKit
import WebKit

let folder = Bundle.main.bundleURL.deletingLastPathComponent()
let executable = folder.deletingLastPathComponent().appendingPathComponent("vial").path
let page = folder.appendingPathComponent("index.html")

// macOS starts apps outside a shell with a bare PATH that omits Homebrew.
let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
setenv("PATH", path + ":/opt/homebrew/bin:/usr/local/bin", 1)

func invoke(_ args: [String]) throws -> [String] {
    let process = Process()
    if args.first == "ssh", args.count == 2,
       args[1].range(of: #"^[a-z0-9][a-z0-9_-]{0,31}\z"#, options: .regularExpression) != nil {
        let script = """
        on run argv
            set cmd to quoted form of item 1 of argv & " ssh " & quoted form of item 2 of argv
            tell application "Terminal"
                do script cmd
                activate
            end tell
        end run
        """
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script, executable, args[1]]
    } else {
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["_panel"] + args
    }
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    let text = String(decoding: data, as: UTF8.self)
    if process.terminationStatus != 0 {
        return ["", text.isEmpty ? "Vial command failed." : String(text.suffix(500))]
    }
    return [args == ["snapshot"] ? text : "", ""]
}

final class Panel: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate, NSPopoverDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let popover = NSPopover()
    let backdrop = NSBox()
    let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 396, height: 648))
    let worker = DispatchQueue(label: "dev.mattmartinez.Vial")

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { return }
        let image = NSImage(size: NSSize(width: 18, height: 20), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(rect: NSRect(x: 5, y: 17, width: 8, height: 2)).fill()
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 6, y: 16))
            for (x, y) in [(12,16), (12,11), (17,2), (16,1), (2,1), (1,2), (6,11)] {
                path.line(to: NSPoint(x: CGFloat(x), y: CGFloat(y)))
            }
            path.close()
            path.move(to: NSPoint(x: 8, y: 16))
            path.line(to: NSPoint(x: 10, y: 16))
            path.line(to: NSPoint(x: 10, y: 10))
            path.line(to: NSPoint(x: 12, y: 7))
            path.line(to: NSPoint(x: 6, y: 7))
            path.line(to: NSPoint(x: 8, y: 10))
            path.close()
            path.windingRule = .evenOdd
            path.fill()
            return true
        }
        image.isTemplate = true
        button.image = image
        button.toolTip = "Vial · Right-click to quit"
        button.target = self
        button.action = #selector(toggle)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        view.navigationDelegate = self
        view.configuration.userContentController.add(self, name: "vial")
        let controller = NSViewController()
        controller.view = view
        popover.contentViewController = controller
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.delegate = self
        backdrop.boxType = .custom
        backdrop.borderWidth = 0
        backdrop.fillColor = NSColor(srgbRed: 0.12, green: 0.06, blue: 0.08, alpha: 1)
        backdrop.autoresizingMask = [.width, .height]
        showWhenPlaced(attempts: 40)
    }

    // macOS places a new menu bar icon and activates the app after launch. A popover opened before that closes.
    func showWhenPlaced(attempts: Int) {
        if attempts == 0 || (NSApp.isActive && item.button?.window?.occlusionState.contains(.visible) == true) {
            show()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.showWhenPlaced(attempts: attempts - 1) }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return false
    }

    @objc func toggle() {
        guard let button = item.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: "Quit Vial", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            menu.popUp(positioning: nil, at: .zero, in: button)
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            show()
        }
    }

    func show() {
        guard let button = item.button, !popover.isShown else { return }
        let height = min(648, (button.window?.screen?.visibleFrame.height ?? 720) - 48)
        popover.contentSize = NSSize(width: 396, height: height)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // The page does not cover the popover's arrow, which is translucent.
        if let content = view.window?.contentView, let frame = content.superview {
            backdrop.frame = frame.bounds
            frame.addSubview(backdrop, positioned: .below, relativeTo: content)
        }
        if view.url == nil {
            view.loadFileURL(page, allowingReadAccessTo: folder)
        } else {
            view.evaluateJavaScript("window.setVisible(true)", completionHandler: nil)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        view.evaluateJavaScript("window.setVisible(false)", completionHandler: nil)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(action.request.url == page ? .allow : .cancel)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, view.url == page,
              let body = message.body as? String,
              let args = try? JSONDecoder().decode([String].self, from: Data(body.utf8)) else { return }
        worker.async {
            let result: [String]
            do { result = try invoke(args) }
            catch { result = ["", error.localizedDescription] }
            DispatchQueue.main.async {
                self.view.callAsyncJavaScript("window.receive(values[0], values[1])",
                    arguments: ["values": result], in: nil, in: .page, completionHandler: nil)
            }
        }
    }
}

let app = NSApplication.shared
let panel = Panel()
app.setActivationPolicy(.accessory)
app.delegate = panel
app.run()
