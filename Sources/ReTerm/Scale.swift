import AppKit

/// Letter sizes as one likes them, as a browser's: ⌘= / ⌘- the words in the windows (what they show), ⌘⇧= / ⌘⇧-
/// the side buttons. Kept, the same in every window. Fonts.words, .buttons and .mono give their sizes times
/// `text`; the side buttons' size, step and width are times `buttons`. What is already written (a field, a
/// text) is made bigger or smaller where it stands, and everything laid out again.
enum Scale {
    static let changed = Notification.Name("Re.scale")
    static let steps: [CGFloat] = [0.75, 0.85, 1, 1.1, 1.2, 1.35, 1.5, 1.7]

    static var text: CGFloat = kept("scale.text")
    static var buttons: CGFloat = kept("scale.buttons")

    private static func kept(_ key: String) -> CGFloat {
        let v = CGFloat(UserDefaults.standard.double(forKey: key))
        return steps.contains(v) ? v : 1
    }

    /// the next step that way from `now` (nil past the ends)
    private static func step(_ now: CGFloat, _ way: Int) -> CGFloat? {
        let i = steps.firstIndex(of: now) ?? 2
        let j = i + way
        return steps.indices.contains(j) ? steps[j] : nil
    }

    /// ⌘= ⌘- (the words) and ⌘⇧= ⌘⇧- (the side buttons); whether it was one of them
    static func key(_ e: NSEvent, words: Bool = true) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .shift, .control, .option])
        let way: Int
        switch e.keyCode {
        case 24: way = 1   // =
        case 27: way = -1  // -
        default: return false
        }
        if mods == [.command, .shift] {
            guard let next = step(buttons, way) else { NSSound.beep(); return true }
            buttons = next
            UserDefaults.standard.set(Double(next), forKey: "scale.buttons")
            relayout()
            return true
        }
        if mods == .command && words {
            guard let next = step(text, way) else { NSSound.beep(); return true }
            let ratio = next / text
            text = next
            UserDefaults.standard.set(Double(next), forKey: "scale.text")
            for w in NSApp.windows { if let v = w.contentView { refont(v, ratio) } }
            relayout()
            return true
        }
        return false
    }

    private static func relayout() {
        NotificationCenter.default.post(name: changed, object: nil)
        func mark(_ v: NSView) {
            v.needsLayout = true
            v.needsDisplay = true
            v.invalidateIntrinsicContentSize()
            v.subviews.forEach(mark)
        }
        for w in NSApp.windows { if let v = w.contentView { mark(v) } }
    }

    /// what is already written, bigger or smaller by `ratio` where it stands
    private static func refont(_ v: NSView, _ ratio: CGFloat) {
        if let t = v as? NSTextView {
            if let s = t.textStorage, s.length > 0 {
                s.beginEditing()
                s.enumerateAttributes(in: NSRange(location: 0, length: s.length)) { attrs, range, _ in
                    if let f = attrs[.font] as? NSFont { s.addAttribute(.font, value: sized(f, ratio), range: range) }
                    if let p = attrs[.paragraphStyle] as? NSParagraphStyle { s.addAttribute(.paragraphStyle, value: spaced(p, ratio), range: range) }
                }
                s.endEditing()
            }
            var typing = t.typingAttributes
            if let f = typing[.font] as? NSFont { typing[.font] = sized(f, ratio) }
            if let p = typing[.paragraphStyle] as? NSParagraphStyle { typing[.paragraphStyle] = spaced(p, ratio) }
            t.typingAttributes = typing
        } else if let f = v as? NSTextField, !(f is RenameField) {
            if f.currentEditor() == nil, f.attributedStringValue.length > 0 {
                f.attributedStringValue = resized(f.attributedStringValue, ratio)
            }
            if let font = f.font { f.font = sized(font, ratio) }
            if let p = f.placeholderAttributedString { f.placeholderAttributedString = resized(p, ratio) }
        }
        v.subviews.forEach { refont($0, ratio) }
    }

    private static func sized(_ f: NSFont, _ ratio: CGFloat) -> NSFont {
        NSFont(descriptor: f.fontDescriptor, size: f.pointSize * ratio) ?? f
    }

    private static func spaced(_ p: NSParagraphStyle, _ ratio: CGFloat) -> NSParagraphStyle {
        let m = (p.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        m.minimumLineHeight *= ratio
        m.maximumLineHeight *= ratio
        m.paragraphSpacing *= ratio
        m.paragraphSpacingBefore *= ratio
        return m
    }

    private static func resized(_ a: NSAttributedString, _ ratio: CGFloat) -> NSAttributedString {
        let m = NSMutableAttributedString(attributedString: a)
        m.enumerateAttributes(in: NSRange(location: 0, length: m.length)) { attrs, range, _ in
            if let f = attrs[.font] as? NSFont { m.addAttribute(.font, value: sized(f, ratio), range: range) }
            if let p = attrs[.paragraphStyle] as? NSParagraphStyle { m.addAttribute(.paragraphStyle, value: spaced(p, ratio), range: range) }
        }
        return m
    }
}
