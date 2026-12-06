import AppKit

/// ⌘I: the hints for the window in front (HintBoard: the same in ReDesk and every Re app). What the window shows
/// fades away; its side buttons and its pieces stay, wherever they stand now (the buttons traded from corner to
/// corner, the pieces from side to side, the title at the top or the foot), each framed, a line drawn from it to
/// a card saying what it is, only while ⌘I is held: let go, they go. A piece says what it is with `Hints.mark`; a side button by its word (HintWords, else its tooltip).
/// a piece drawn in only part of itself (a column of dashes): where, in its own points
protocol HintShaped {
    var hintRect: NSRect { get }
}

enum Hints {
    private final class Told {
        let hint: () -> Hint
        init(_ hint: @escaping () -> Hint) { self.hint = hint }
    }

    private static let marked = NSMapTable<NSView, Told>.weakToStrongObjects()
    private(set) static var shown = false
    private static var board: HintBoard?
    private static var faded: [(NSView, CGFloat)] = []
    private static var watchers: [NSObjectProtocol] = []
    private static var monitor: Any?

    /// a piece of the window, and what it is
    static func mark(_ view: NSView, _ name: String, _ words: String) {
        marked.setObject(Told { Hint(name: name, words: words) }, forKey: view)
    }

    /// … what it is said as it is then (its name as it is written now)
    static func mark(_ view: NSView, _ hint: @escaping () -> Hint) {
        marked.setObject(Told(hint), forKey: view)
    }

    static func start() {
        // ⌘I held: shown (its repeats typing nothing); I or ⌘ let go, Esc, any other key or a click: gone
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { e in
            let mods = e.modifierFlags.intersection([.command, .shift, .control, .option])
            if e.type == .flagsChanged {
                if shown && !mods.contains(.command) { hide() }
                return e
            }
            if e.type == .keyUp {
                if shown && e.keyCode == 34 { hide(); return nil }
                return e
            }
            if e.keyCode == 34 && mods == .command {
                if e.isARepeat { return shown ? nil : e }
                guard !Words.renaming else { return e }
                if !shown { show() }
                return nil
            }
            if shown {
                hide()
                return nil
            }
            return e
        }
    }

    /// where in it it is drawn: a side button's letters, a line's words (as wide as they are), else as it says, or all of it
    private static func ink(_ v: NSView) -> NSRect {
        if let s = v as? HintShaped { return s.hintRect }
        // a side button: all of it, as its frame when chosen
        if v is SideButton { return v.bounds }
        if let f = v as? NSTextField {
            let text = f.attributedStringValue.length > 0 ? f.attributedStringValue
                : f.placeholderAttributedString ?? f.placeholderString.map { NSAttributedString(string: $0, attributes: [.font: f.font ?? Fonts.words(16)]) }
            if let text, text.length > 0 {
                let font = text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont ?? f.font ?? Fonts.words(16)
                let kern = text.attribute(.kern, at: text.length - 1, effectiveRange: nil) as? CGFloat ?? 0
                let area = f.cell?.drawingRect(forBounds: f.bounds) ?? f.bounds
                // drawn with the last letter's space after it: the letters themselves are that much to the left
                let full = min(ceil(text.size().width), area.width), w = max(0, full - kern)
                let x: CGFloat
                // the words' own alignment if they have one (a label's is often only in its words)
                var align = f.alignment
                if let p = text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle, p.alignment != .natural { align = p.alignment }
                switch align {
                case .left, .natural: x = area.minX + 2
                case .right: x = area.maxX - full - 2
                default: x = area.midX - full / 2
                }
                // the line's top, its baseline under it, the capitals over that: framed evenly round those
                let base = font.ascender
                let cap = font.capHeight
                let r: NSRect
                if f.isFlipped {
                    r = NSRect(x: x, y: area.minY + base - cap - 1, width: w, height: cap + 2)
                } else {
                    r = NSRect(x: x, y: area.maxY - base - 1, width: w, height: cap + 2)
                }
                return r
            }
        } else if let b = v as? WordButton, !b.word.isEmpty {
            let text = NSAttributedString(string: b.word, attributes: [.font: b.font])
            let size = text.size()
            let w = min(ceil(size.width), b.bounds.width), h = b.font.capHeight + 2
            return NSRect(x: b.bounds.midX - w / 2, y: b.bounds.midY - h / 2, width: w, height: h)
        }
        return v.bounds
    }

    private static func hint(for v: NSView) -> Hint? {
        if let b = v as? SideButton {
            // joined to another window (Monolith): not shown, nothing to say
            if Monolith.joined(b.window) { return nil }
            let words = b.title ?? HintWords.all[b.key ?? b.word] ?? ""
            return Hint(name: b.shown, words: words)
        }
        return marked.object(forKey: v)?.hint()
    }

    static func show() {
        guard !shown, let window = NSApp.keyWindow, let root = window.contentView else { return }
        // laid out now, so nothing lays itself out (and shows itself again) once it has faded
        root.layoutSubtreeIfNeeded()
        // the window's targets: the side buttons and the marked pieces shown now, and what holds them
        var targets: [(NSView, Hint)] = []
        var holding = Set<ObjectIdentifier>()
        func find(_ v: NSView) -> Bool {
            var has = false
            for s in v.subviews where !s.isHidden && s.alphaValue > 0.01 {
                if let h = hint(for: s) {
                    let r = s.convert(ink(s), to: root)
                    if r.width > 1, r.height > 1, r.intersects(root.bounds) {
                        targets.append((s, h))
                        has = true
                    }
                } else if find(s) {
                    has = true
                }
            }
            if has { holding.insert(ObjectIdentifier(v)) }
            return has
        }
        _ = find(root)
        guard !targets.isEmpty else { return }
        shown = true

        // what the window shows fades away; the glass, the targets and what holds them stay
        let targetIDs = Set(targets.map { ObjectIdentifier($0.0) })
        faded = []
        func fade(_ v: NSView) {
            for s in v.subviews where !s.isHidden {
                let id = ObjectIdentifier(s)
                if targetIDs.contains(id) { continue }
                // (what holds a target, the glass too, is gone into; the glass itself stays)
                if holding.contains(id) { fade(s); continue }
                if s is NSVisualEffectView { continue }
                faded.append((s, s.alphaValue))
            }
        }
        fade(root)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for (v, _) in faded { v.animator().alphaValue = 0 }
        }

        let board = HintBoard(frame: root.bounds, targets: targets.map { v, h in
            // in the board's points (from the bottom left), whatever the window's own way up
            var r = v.convert(ink(v), to: root)
            if root.isFlipped { r.origin.y = root.bounds.height - r.maxY }
            return HintBoard.Target(rect: r, hint: h, pad: v is SideButton ? 0 : 7)
        }, nameFont: Fonts.side(11), wordsFont: Fonts.words(13))
        board.autoresizingMask = [.width, .height]
        board.sign = Bundle.main.image(forResource: "sign")
        board.onClick = { hide() }
        root.addSubview(board)
        self.board = board
        board.show()

        let center = NotificationCenter.default
        watchers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { _ in hide() })
        watchers.append(center.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) { _ in hide() })
        watchers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in hide() })
    }

    static func hide() {
        guard shown else { return }
        shown = false
        watchers.forEach(NotificationCenter.default.removeObserver)
        watchers = []
        let b = board
        board = nil
        b?.hide { b?.removeFromSuperview() }
        let back = faded
        faded = []
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1)
            for (v, a) in back { v.animator().alphaValue = a }
        }
    }
}
