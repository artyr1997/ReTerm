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
        window.makeFirstResponder(field)
    }
}

/// An unseen field that takes what is typed for a word of four (the keyboard's input methods with it, so any
/// script): it tells each change; Enter ends it with exactly four (else nothing happens), or with nothing (its
/// own word again); Esc, or the focus gone, ends it unchanged (nil).
final class RenameField: NSTextField, NSTextFieldDelegate {
    var onChange: ((String) -> Void)?
    var onEnd: ((String?) -> Void)?
    private var done = false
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

    private func end(_ text: String?) {
        guard !done else { return }
        done = true
        onEnd?(text)
    }

    func controlTextDidChange(_ obj: Notification) {
        var text = stringValue.replacingOccurrences(of: "\n", with: "")
        if text.count > Self.length { text = String(text.prefix(Self.length)); stringValue = text }
        onChange?(text)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            let text = stringValue
            if text.isEmpty || text.count == Self.length { end(text) } else { NSSound.beep() }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            end(nil)
            return true
        default:
            return false
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) { end(nil) }
}
