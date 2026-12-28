import AppKit

// --render <dir>: drawn into pictures, out of sight, from what is made up in a folder of its own: a few
// commands run in /tmp, a tab kept from before; with its commands listed (⌘H) and without.

enum Render {
    static func run(into dir: String) {
        let root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("reterm-render-\(getpid())")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        Saved.root = root
        TermPage.userFiles = root.path
        let t = Date().timeIntervalSince1970 * 1000
        Saved.setJSON("sessions", [["id": t - 5000, "started": t - 5000, "last": t - 5000, "place": "~/Projects", "cwd": "/tmp",
                                    "blocks": [["command": "git status", "html": "On branch main", "status": 0, "fullscreen": false]]]])
        for (name, size) in [("wide", NSSize(width: 1280, height: 820)), ("small", NSSize(width: 640, height: 420))] {
            let w = TermWindow(frame: NSRect(origin: .zero, size: size))
            w.main.start()
            w.main.page?.typeForRender(["cd /tmp", "echo 'hello from ReTerm'", "printf '\\e[31mred\\e[0m \\e[32mgreen\\e[0m \\e[1mbold\\e[0m\\n'", "false"])
            let until = Date().addingTimeInterval(4)
            while Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            shoot(w, "\(dir)/term-\(name).png")
            w.main.toggleCommands()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            shoot(w, "\(dir)/term-commands-\(name).png")
            w.main.toggleCommands()
            w.main.end()
        }
        try? FileManager.default.removeItem(at: root)
    }

    private static func shoot(_ w: NSWindow, _ path: String) {
        guard let view = w.contentView else { return }
        view.frame = NSRect(origin: .zero, size: w.frame.size)
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let out = NSImage(size: view.bounds.size)
        out.lockFocus()
        NSColor(white: 0.16, alpha: 1).setFill()
        view.bounds.fill()
        rep.draw(in: view.bounds)
        out.unlockFocus()
        if let tiff = out.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }
}
