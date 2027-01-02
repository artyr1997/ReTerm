import AppKit

/// Where the window's pieces stand, as one likes them, kept: the side buttons traded corner for corner, and the
/// title's line traded with the line at the foot. Set with ReDesk's keys while this app is in front (⌃ and a
/// corner's number held, 1 top left, 2 top right, 3 bottom left, 4 bottom right, whichever button stands
/// there, then an arrow: that button to the next corner that way; ⌃⌥← / →: its side pieces to the other side; ⌃⌥↑ / ↓: the title at the top or at the foot); ReDesk tells it (com.artursavytskyi.re.arrange). What moves leaves and
/// comes back quietly, as ReDesk's pieces do: a fade as it drifts a few points its way, in again settling there.
enum Arrange {
    /// the corners top left, top right, bottom left, bottom right: which one's buttons (as the app puts them)
    /// stand in each
    static var order: [Int] {
        get {
            let kept = (UserDefaults.standard.string(forKey: "arrange.corners") ?? "").compactMap { $0.wholeNumberValue }
            return kept.sorted() == [0, 1, 2, 3] ? kept : [0, 1, 2, 3]
        }
        set { UserDefaults.standard.set(newValue.map(String.init).joined(), forKey: "arrange.corners") }
    }

    /// the title on the line at the foot, what stood there on the title's line
    static var bandsTraded: Bool {
        get { UserDefaults.standard.bool(forKey: "arrange.bands") }
        set { UserDefaults.standard.set(newValue, forKey: "arrange.bands") }
    }

    /// the window's pieces on its sides (its widgets: tabs, lists, the side choices) on the other side
    static var sidesTraded: Bool {
        get { UserDefaults.standard.bool(forKey: "arrange.sides") }
        set { UserDefaults.standard.set(newValue, forKey: "arrange.sides") }
    }

    /// where a button the app puts in a corner stands now
    static func corner(left: Bool, top: Bool) -> (left: Bool, top: Bool) {
        let home = (top ? 0 : 2) + (left ? 0 : 1)
        let slot = order.firstIndex(of: home) ?? home
        return (slot % 2 == 0, slot < 2)
    }

    /// a new window at a place ReDesk chose (cells picked on its plus board, and this app's letter)
    static var openAt: ((NSRect) -> Void)?

    static func start() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.artursavytskyi.re.open"), object: nil, queue: .main) { note in
            // "<bundle> <x> <y> <width> <height>", in the screens' points (from the main one's bottom left)
            let parts = (note.object as? String ?? "").split(separator: " ").map(String.init)
            guard parts.count == 5, parts[0] == Bundle.main.bundleIdentifier else { return }
            let n = parts.dropFirst().compactMap { Double($0) }
            guard n.count == 4, n[2] > 0, n[3] > 0 else { return }
            NSApp.activate(ignoringOtherApps: true)
            openAt?(NSRect(x: n[0], y: n[1], width: n[2], height: n[3]))
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.artursavytskyi.re.arrange"), object: nil, queue: .main) { note in
            // "<bundle> <button1…4|rename1…4|bands|sides> <left|right|up|down|here>"
            let parts = (note.object as? String ?? "").split(separator: " ").map(String.init)
            guard parts.count == 3, parts[0] == Bundle.main.bundleIdentifier else { return }
            switch parts[1] {
            case let what where what.hasPrefix("rename"):
                if let n = Int(what.dropFirst(6)), (1...4).contains(n) { renameAt(n - 1) }
            case let what where what.hasPrefix("button"):
                if let n = Int(what.dropFirst(6)), (1...4).contains(n) { moveButton(parts[2], from: n - 1) }
            case "bands": moveBands(parts[2])
            case "sides": moveSides(parts[2])
            default: break
            }
        }
    }

    /// the buttons standing in that corner now (0 top left … 3 bottom right), whichever they are, to the next
    /// corner that way, trading places with those there; the other two corners stay
    private static func moveButton(_ way: String, from: Int) {
        let to: Int?
        switch way {
        case "left": to = from % 2 == 1 ? from - 1 : nil
        case "right": to = from % 2 == 0 ? from + 1 : nil
        case "up": to = from >= 2 ? from - 2 : nil
        case "down": to = from < 2 ? from + 2 : nil
        default: to = nil
        }
        guard let to else { return }
        glide {
            var o = order
            o.swapAt(from, to)
            order = o
        }
    }

    /// → the pieces on the left to the right (and those on the right to the left), ← back
    private static func moveSides(_ way: String) {
        let traded = way == "right"
        guard (way == "left" || way == "right"), traded != sidesTraded else { return }
        glide { sidesTraded = traded }
    }

    /// ⌃, a corner's number and Enter (told by ReDesk): the side button standing in that corner of the window
    /// in front (0 top left … 3 bottom right) renamed, its word typed anew
    private static func renameAt(_ corner: Int) {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.orderedWindows.first(where: \.isVisible),
              let content = window.contentView else { return }
        var found: [SideButton] = []
        func collect(_ v: NSView) {
            for s in v.subviews where !s.isHidden && s.alphaValue > 0.01 {
                if let b = s as? SideButton { found.append(b) } else { collect(s) }
            }
        }
        collect(content)
        let size = content.bounds.size
        let want = NSPoint(x: corner % 2 == 0 ? 0 : size.width, y: corner < 2 ? size.height : 0)
        // the one in that quarter of the window, nearest its corner
        let inQuarter = found.compactMap { b -> (SideButton, CGFloat)? in
            let r = b.convert(b.bounds, to: content)
            let c = content.isFlipped ? NSPoint(x: r.midX, y: size.height - r.midY) : NSPoint(x: r.midX, y: r.midY)
            guard (c.x < size.width / 2) == (corner % 2 == 0), (c.y > size.height / 2) == (corner < 2) else { return nil }
            return (b, hypot(c.x - want.x, c.y - want.y))
        }
        if let b = inQuarter.min(by: { $0.1 < $1.1 })?.0 { Words.rename(b) }
    }

    /// ↑ the title back at the top, ↓ to the foot
    private static func moveBands(_ way: String) {
        let traded = way == "down"
        guard (way == "up" || way == "down"), traded != bandsTraded else { return }
        glide { bandsTraded = traded }
    }

    /// how many moves have begun: a later one takes over from one still under way
    private static var moves = 0
    /// those still on their way: put where they go at once when another move begins
    private static var inFlight: [(view: NSView, to: NSRect, alpha: CGFloat)] = []

    /// The change made, every window laid out again, and what moved by it (the same size, elsewhere) taken
    /// there quietly; the rest keeps still.
    private static func glide(_ change: () -> Void) {
        for m in inFlight { m.view.alphaValue = m.alpha; m.view.frame = m.to }
        inFlight = []
        let roots = NSApp.windows.filter(\.isVisible).compactMap(\.contentView)
        var before: [(view: NSView, frame: NSRect, alpha: CGFloat)] = []
        func collect(_ v: NSView, _ root: NSView) {
            for s in v.subviews where !s.isHidden {
                before.append((s, s.convert(s.bounds, to: root), s.alphaValue))
                collect(s, root)
            }
        }
        for r in roots { collect(r, r) }
        change()
        Spacing.relayout()
        for r in roots { r.layoutSubtreeIfNeeded() }
        moves += 1
        let mine = moves
        var moving: [(view: NSView, from: NSRect, to: NSRect, alpha: CGFloat)] = []
        for (v, was, alpha) in before {
            guard let sup = v.superview, let root = v.window?.contentView, !v.isHidden, alpha > 0 else { continue }
            let now = v.convert(v.bounds, to: root)
            guard abs(now.width - was.width) < 0.5, abs(now.height - was.height) < 0.5,
                  hypot(now.minX - was.minX, now.minY - was.minY) > 1 else { continue }
            // carried by a piece that moves itself: it goes with it
            if moving.contains(where: { v.isDescendant(of: $0.view) }) { continue }
            moving.append((v, sup.convert(was, from: root), v.frame, alpha))
        }
        guard !moving.isEmpty else { return }
        inFlight = moving.map { ($0.view, $0.to, $0.alpha) }
        let drift: CGFloat = 8
        let step = { (from: NSRect, to: NSRect) -> CGVector in
            let dx = to.midX - from.midX, dy = to.midY - from.midY, d = max(hypot(dx, dy), 1)
            return CGVector(dx: dx / d * drift, dy: dy / d * drift)
        }
        for m in moving { m.view.frame = m.from }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            for m in moving {
                let v = step(m.from, m.to)
                m.view.animator().alphaValue = 0
                m.view.animator().frame = m.from.offsetBy(dx: v.dx, dy: v.dy)
            }
        }, completionHandler: {
            guard mine == moves else { return }
            for m in moving {
                let v = step(m.from, m.to)
                m.view.frame = m.to.offsetBy(dx: -v.dx, dy: -v.dy)
            }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.45
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1)
                for m in moving {
                    m.view.animator().alphaValue = m.alpha
                    m.view.animator().frame = m.to
                }
            }, completionHandler: { if mine == moves { inFlight = [] } })
        })
    }
}
