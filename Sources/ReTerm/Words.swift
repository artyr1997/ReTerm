import AppKit

/// The side buttons' words as one likes them: a right click on a button and its word typed anew, exactly four
/// characters, in any language or script (Enter keeps it, Esc leaves it as it was; Enter with nothing typed
/// gives it its own word again). Kept, the same in every window.
enum Words {
    static let changed = Notification.Name("Re.words")
    /// a word being typed: the app's own keys wait
    static var renaming = false

    private static var kept: [String: String] { UserDefaults.standard.dictionary(forKey: "words") as? [String: String] ?? [:] }

    /// the word put in place of this one (its key: the word, or what it stands as), if any
    static func own(_ key: String) -> String? { kept[key] }

    static func set(_ key: String, _ value: String?) {
        var d = kept
        d[key] = value
        UserDefaults.standard.set(d, forKey: "words")
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// A right click on a side button: its word typed anew, in its place, letter under letter, the places
    /// still to fill dotted.
    static func rename(_ b: SideButton) {
        guard let window = b.window, b.editing == nil else { return }
        let before = window.firstResponder
        let field = RenameField()
        field.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
        b.addSubview(field)
        b.editing = ""
        renaming = true
        field.onChange = { b.editing = $0 }
        field.onEnd = { text in
            renaming = false
            field.removeFromSuperview()
            b.editing = nil
            if let text {
                if text.isEmpty { set(b.key ?? b.word, nil) } else { set(b.key ?? b.word, text) }
            }
            if let before, before !== field, (before as? NSView)?.window === window { window.makeFirstResponder(before) }
        }
        field.owner = b
        field.start(in: window)
    }
}

/// An unseen field that takes what is typed for a word of four (the keyboard's input methods with it, so any
/// script): it tells each change, in capitals. The fourth character keeps the word at once; Enter with nothing typed
/// gives the word its own again; Esc, a click anywhere (a right click on the same button too), another app or window in
/// front: it ends unchanged (nil), the word back as it was.
final class RenameField: NSTextField, NSTextFieldDelegate {
    var onChange: ((String) -> Void)?
    var onEnd: ((String?) -> Void)?
    /// the button or word being renamed: a click on it ends it, and does nothing else
    weak var owner: NSView?
    private var done = false
    private var monitors: [Any] = []
    private var watchers: [NSObjectProtocol] = []
    static let length = 4

    init() {
        super.init(frame: .zero)
        delegate = self
        isBordered = false
        drawsBackground = false
        focusRingType = .none
        alphaValue = 0.01
        textColor = .clear
    }

    required init?(coder: NSCoder) { fatalError() }

    /// typing begins: the keys and the clicks watched until it ends
    func start(in window: NSWindow) {
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] e in
            guard let self, !self.done else { return e }
            // a word being composed (an input method): its own Enter and Esc
            if (self.currentEditor() as? NSTextView)?.hasMarkedText() == true { return e }
            switch e.keyCode {
            case 53: self.end(nil); return nil
            case 36, 76: self.keep(); return nil
            default: return e
            }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] e in
            guard let self, !self.done else { return e }
            let onOwner = self.owner.map { o in o.window === e.window && o.bounds.contains(o.convert(e.locationInWindow, from: nil)) } ?? false
            self.end(nil)
            return onOwner ? nil : e
        }) { monitors.append(m) }
        let center = NotificationCenter.default
        watchers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.end(nil) })
        watchers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in self?.end(nil) })
        if !window.makeFirstResponder(self) { end(nil) }
    }

    private func keep() {
        let text = stringValue
        if text.isEmpty || text.count == Self.length { end(text) } else { NSSound.beep() }
    }

    private func end(_ text: String?) {
        guard !done else { return }
        done = true
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        watchers.forEach(NotificationCenter.default.removeObserver)
        watchers = []
        onEnd?(text)
    }

    /// in capitals as it is typed (a script without them as it is); the fourth one typed keeps it at once
    func controlTextDidChange(_ obj: Notification) {
        let composing = (currentEditor() as? NSTextView)?.hasMarkedText() == true
        var text = stringValue.replacingOccurrences(of: "\n", with: "")
        if text.count > Self.length { text = String(text.prefix(Self.length)) }
        if !composing {
            text = text.uppercased()
            if text != stringValue { stringValue = text }
        }
        onChange?(text)
        if !composing && text.count == Self.length { end(text) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): keep(); return true
        case #selector(NSResponder.cancelOperation(_:)): end(nil); return true
        default: return false
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) { end(nil) }
}
