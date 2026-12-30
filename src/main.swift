import Cocoa
import WebKit

final class App: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    let root = Bundle.main.resourceURL!
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let nonce = UUID().uuidString
    let writer = DispatchQueue(label: "pty.input")
    var window: NSWindow!
    var web: WKWebView!
    var fd: Int32 = -1
    var child: Int32 = -1
    let demo = CommandLine.arguments.contains("--sgf-demo")
    let testing = CommandLine.arguments.contains("--self-test")

    struct Entry: Codable {
        let source: String
        let date: Double
    }
    var historyDirectory: URL {
        if testing { return folder }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Awesome Shell")
    }

    func history(_ op: String, _ value: String) {
        let dir = historyDirectory
        let file = dir.appendingPathComponent("history.json")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            let lock = open(dir.appendingPathComponent("history.lock").path, O_CREAT | O_RDWR, 0o600)
            guard lock >= 0 else { throw CocoaError(.fileWriteNoPermission) }
            defer { close(lock) }
            guard flock(lock, LOCK_EX) == 0 else { throw CocoaError(.fileWriteUnknown) }
            var entries = [Entry]()
            if op == "clearHistory" {
                if FileManager.default.fileExists(atPath:file.path) {
                    try FileManager.default.removeItem(at:file)
                }
            } else {
                if FileManager.default.fileExists(atPath:file.path) {
                    entries = try JSONDecoder().decode([Entry].self, from:Data(contentsOf:file))
                }
                if op == "remember" {
                    entries.removeAll { $0.source == value }
                    entries.insert(Entry(source:value,date:Date().timeIntervalSince1970*1000),at:0)
                    entries = Array(entries.prefix(50))
                    try JSONEncoder().encode(entries).write(to:file,options:.atomic)
                }
            }
            let data = try JSONEncoder().encode(entries).base64EncodedString()
            web.evaluateJavaScript("showHistory('\(data)')")
        } catch {
            web.evaluateJavaScript("historyError()")
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                attributes: [.posixPermissions: 0o700])
        } catch { fatalError(error.localizedDescription) }
        let menu = NSMenu()
        for (title, entries) in [
            ("Awesome Shell", [("Quit Awesome Shell","terminate:","q")]),
            ("Edit", [("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),
                      ("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")]),
            ("Window", [("Close","performClose:","w"),("Minimize","performMiniaturize:","m")])
        ] {
            let sub = NSMenu(title: title)
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = sub
            for (label, action, key) in entries {
                sub.addItem(withTitle: label, action: NSSelectorFromString(action), keyEquivalent: key)
            }
        }
        NSApp.mainMenu = menu
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "host")
        web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        window = NSWindow(contentRect: NSRect(x:0,y:0,width:980,height:640),
                          styleMask:[.titled,.closable,.resizable,.miniaturizable], backing:.buffered,defer:false)
        window.title = demo ? "Awesome Shell · SGF Demo" : "Awesome Shell"
        window.minSize = NSSize(width:520,height:340)
        window.isReleasedWhenClosed = false
        window.contentView = web
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        web.loadFileURL(root.appendingPathComponent("index.html"), allowingReadAccessTo:root)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(action.request.url?.absoluteURL == root.appendingPathComponent("index.html").absoluteURL ? .allow : .cancel)
    }

    func start() {
        guard child == -1 else { return }
        if FileManager.default.currentDirectoryPath == "/" {
            _ = FileManager.default.changeCurrentDirectoryPath(NSHomeDirectory())
        }
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let scripts = historyDirectory.appendingPathComponent("Scripts")
        let bin = root.appendingPathComponent("bin").path
        do {
            try FileManager.default.createDirectory(at:scripts, withIntermediateDirectories:true,
                attributes:[.posixPermissions:0o700])
            // Copy once. An existing file or symlink always belongs to the user.
            for name in ["recent","help","folders"] {
                let target=scripts.appendingPathComponent(name)
                do {
                    try FileManager.default.copyItem(at:root.appendingPathComponent("scripts/"+name),to:target)
                } catch let error as CocoaError where error.code == .fileWriteFileExists {
                    continue
                }
            }
            if testing {
                let probe = scripts.appendingPathComponent("awesome-probe")
                try "#!/bin/sh\necho scripts-ok\n".write(to:probe,atomically:true,encoding:.utf8)
                chmod(probe.path,0o700)
            }
        } catch { NSLog("Scripts: %@",error.localizedDescription) }
        setenv("AWESOME_SCRIPTS",scripts.path,1)
        setenv("AWESOME_BIN",bin,1)
        setenv("AWESOME_SGF_EXAMPLE",root.appendingPathComponent("capture.sgf").path,1)
        setenv("PATH",bin+":"+scripts.path+":"+(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"),1)
        if testing { setenv("AWESOME_SELFTEST_DIR", folder.path, 1) }
        let rows = OutputRows(nonce:nonce,folder:folder)
        child = start_shell(shell, root.appendingPathComponent("startup.py").path, folder.path, nonce, &fd)
        guard child > 0 else { web.evaluateJavaScript("ended()"); return }
        web.evaluateJavaScript("connected('\(nonce)',\(testing),\(demo))")
        DispatchQueue.global().async { [self] in
            var bytes = [UInt8](repeating:0,count:32768)
            let slots = DispatchSemaphore(value: 8)
            while true {
                let n = read(fd,&bytes,bytes.count)
                if n < 0 && errno == EINTR { continue }
                if n <= 0 { break }
                let chunk = Data(bytes.prefix(n))
                rows.receive(chunk)
                let data = chunk.base64EncodedString()
                slots.wait()
                DispatchQueue.main.async {
                    self.web.evaluateJavaScript("output('\(data)')") { _,_ in slots.signal() }
                }
            }
            waitpid(child,nil,0)
            DispatchQueue.main.async { self.child = 0; self.web.evaluateJavaScript("ended()") }
        }
    }

    func send(_ input:String) {
        writer.async { [self] in
            Data(input.utf8).withUnsafeBytes { buf in
                var offset = 0
                while offset < buf.count {
                    let n = write(fd,buf.baseAddress! + offset,buf.count-offset)
                    if n < 0 && errno == EINTR { continue }
                    if n <= 0 { break }
                    offset += n
                }
            }
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let m = message.body as? [String:Any],
              let op = m["op"] as? String else { return }
        let value = m["value"] as? String ?? ""
        switch op {
        case "start": start()
        case "input": send(value)
        case "resize":
            if let r = m["rows"] as? Int32, let c = m["cols"] as? Int32 { resize_shell(fd,r,c) }
        case "remember", "readHistory", "clearHistory": history(op, value)
        case "run":
            guard let pid = m["pid"] as? Int32, pid > 0, tcgetpgrp(fd) == pid else {
                web.evaluateJavaScript("failed('前台进程已改变，请返回 Python 主提示符')"); return
            }
            let key = UUID().uuidString.replacingOccurrences(of:"-",with:"")
            do {
                try value.write(to:folder.appendingPathComponent(key),atomically:true,encoding:.utf8)
                send("__import__('sys').ps1.run('\(key)')\r")
            } catch { web.evaluateJavaScript("failed('无法写入临时文件')") }
        case "testSize" where testing:
            if let w=m["w"] as? Int, let h=m["h"] as? Int {
                window.setContentSize(NSSize(width:w,height:h))
            }
        case "geometry" where testing: print(value)
        case "boardSnapshot" where testing || demo:
            web.takeSnapshot(with:nil) { image,_ in
                guard let data=image?.tiffRepresentation,
                      let png=NSBitmapImageRep(data:data)?.representation(using:.png,properties:[:]) else { return }
                try? png.write(to:self.root.deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent(self.demo ? "demo-preview.png" : value == "cursor" ? "cursor-preview.png" : "board-preview.png"))
            }
        case "result" where testing:
            print(value)
            cleanup()
            exit(value == "PASS" ? 0 : 1)
        default: break
        }
    }

    func cleanup() {
        if child > 0 {
            let group = tcgetpgrp(fd)
            if group > 0 { kill(-group,SIGHUP) }
            kill(child,SIGHUP)
        }
        try? FileManager.default.removeItem(at:folder)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification:Notification) { cleanup() }
}
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
