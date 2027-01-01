import AppKit

// The conversation with the shell: the commands typed on the left (⌘H), the conversation (its newest at the
// bottom), the line to type under it, its name at the top; the tabs' dashes down the side columns.

// ── the commands' list: the commands typed in the tab, the one in sight underlined; a click goes back to it ──

struct Item {
    let id: String
    let title: String
    var badge: String? = nil
    var hint: String? = nil
}

final class HistoryList: Flipped {
    let scroll = FadeScroll()
    private let doc = RowsDrawer()
    var items: [Item] = [] { didSet { relayout() } }
    var shown: String? { didSet { doc.needsDisplay = true } }
    var pick: ((String) -> Void)?
    /// a row deleted (a right click on it, Delete): only where the page lets its rows go
    var remove: ((String) -> Void)?
    /// only the ones whose name has this (the search)
    var query = "" { didSet { relayout() } }
    /// a small window: the rows as ReNote's notes (16, further apart)
    var large = false { didSet { if large != oldValue { relayout() } } }

    private var rowH: CGFloat { large ? 36 : 31 }
    private var gap: CGFloat { large ? 0 : 4 }

    override init(frame: NSRect) {
        super.init(frame: frame)
        doc.list = self
        scroll.documentView = doc
        addSubview(scroll)
        let click = NSClickGestureRecognizer(target: self, action: #selector(clicked(_:)))
        doc.addGestureRecognizer(click)
        NotificationCenter.default.addObserver(forName: Lang.changed, object: nil, queue: .main) { [weak self] _ in self?.doc.needsDisplay = true }
    }

    required init?(coder: NSCoder) { fatalError() }

    private var rows: [(id: String?, title: String, badge: String?, on: Bool)] {
        var all: [(String?, String, String?, Bool)] = []
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        for i in items where q.isEmpty || i.title.lowercased().contains(q) { all.append((i.id, i.title, i.badge, i.id == shown)) }
        return all
    }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        relayout()
    }

    private func relayout() {
        let n = CGFloat(rows.count)
        doc.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(n * rowH + max(0, n - 1) * gap, scroll.contentSize.height))
        doc.needsDisplay = true
        doc.toolTip = nil
        doc.removeAllToolTips()
        for (i, row) in rows.enumerated() {
            guard let id = row.id, let item = items.first(where: { $0.id == id }) else { continue }
            doc.addToolTip(rect(i), owner: (item.hint ?? item.title) as NSString, userData: nil)
        }
        scroll.update()
    }

    private func rect(_ i: Int) -> NSRect {
        NSRect(x: 0, y: CGFloat(i) * (rowH + gap), width: doc.bounds.width, height: rowH)
    }

    override func draw(_ dirtyRect: NSRect) {}

    /// a right click on a row: a menu with Delete, where rows can go
    func menu(at p: NSPoint) -> NSMenu? {
        guard remove != nil else { return nil }
        let i = Int(p.y / (rowH + gap))
        let all = rows
        guard i >= 0, i < all.count, let id = all[i].id else { return nil }
        let menu = NSMenu()
        let item = NSMenuItem(title: Lang.shared.tx("Delete"), action: #selector(deleteRow(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = id
        menu.addItem(item)
        return menu
    }

    @objc private func deleteRow(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { remove?(id) }
    }

    @objc private func clicked(_ g: NSClickGestureRecognizer) {
        let p = g.location(in: doc)
        let i = Int(p.y / (rowH + gap))
        let all = rows
        guard i >= 0, i < all.count else { return }
        if let id = all[i].id { pick?(id) }
    }

    func drawRows(in view: NSView) {
        for (i, row) in rows.enumerated() {
            let r = rect(i)
            var attrs: [NSAttributedString.Key: Any] = [
                .font: Fonts.words(large ? 16 : 14),
                .foregroundColor: NSColor(white: 1, alpha: 0.8 * (row.on ? 1 : 0.75)),
            ]
            if row.on {
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                attrs[.underlineColor] = Ink.text
            }
            let p = NSMutableParagraphStyle()
            p.lineBreakMode = .byTruncatingTail
            attrs[.paragraphStyle] = p
            let badgeW: CGFloat
            if let badge = row.badge {
                let b = attributed(badge, Fonts.words(11.2), NSColor(white: 1, alpha: 0.8 * 0.6))
                badgeW = b.size().width + 10
                b.draw(at: NSPoint(x: r.maxX - b.size().width, y: r.minY + 8))
            } else {
                badgeW = 0
            }
            NSAttributedString(string: row.title, attributes: attrs)
                .draw(with: NSRect(x: large ? 8 : 6.3, y: r.minY + (large ? 7 : 5), width: r.width - 12.6 - badgeW, height: large ? 23 : 21), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }

    /// the one shown kept in sight
    func reveal() {
        guard let i = rows.firstIndex(where: { $0.on }) else { return }
        doc.scrollToVisible(rect(i).insetBy(dx: 0, dy: -FadeScroll.fade))
    }

}

/// draws the history's rows (its document view is a plain Flipped)
private final class RowsDrawer: Flipped {
    weak var list: HistoryList?
    override func draw(_ dirtyRect: NSRect) { list?.drawRows(in: self) }
    override func menu(for event: NSEvent) -> NSMenu? { list?.menu(at: convert(event.locationInWindow, from: nil)) }
}

// ── the conversation: its newest at the bottom; selectable; its edges fading where more is hidden ──

final class Transcript: NSTextView {
    /// the conversation's pieces (a message, an answer…), each one or more paragraphs
    private(set) var segments: [NSAttributedString] = []
    var onWidth: ((CGFloat) -> Void)?
    /// its pieces changed (the turns down the right column read anew)
    var onChange: (() -> Void)?
    private var lastWidth: CGFloat = 0
    /// the room under the last piece
    var bottomPad: CGFloat = 12

    static func make() -> (FadeScroll, Transcript) {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        let text = Transcript(frame: NSRect(x: 0, y: 0, width: 100, height: 100), textContainer: container)
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.minSize = .zero
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.drawsBackground = false
        text.isEditable = false
        text.isSelectable = true
        text.isRichText = true
        text.textContainerInset = .zero
        text.selectedTextAttributes = [.backgroundColor: NSColor(white: 1, alpha: 0.18)]
        text.linkTextAttributes = [.foregroundColor: Ink.text, .underlineStyle: NSUnderlineStyle.single.rawValue]
        let scroll = FadeScroll()
        scroll.documentView = text
        return (scroll, text)
    }

    /// the pieces sit at the bottom while they don't fill it
    override var textContainerOrigin: NSPoint {
        guard let layout = layoutManager, let container = textContainer else { return .zero }
        let used = layout.usedRect(for: container).height
        let visible = enclosingScrollView?.contentSize.height ?? bounds.height
        return NSPoint(x: 0, y: max(0, visible - used - bottomPad))
    }

    override func setFrameSize(_ newSize: NSSize) {
        var size = newSize
        let visible = enclosingScrollView?.contentSize.height ?? 0
        if let layout = layoutManager, let container = textContainer {
            size.height = max(visible, layout.usedRect(for: container).height + bottomPad)
        }
        super.setFrameSize(size)
        if abs(size.width - lastWidth) > 0.5 {
            lastWidth = size.width
            onWidth?(size.width)
        }
    }

    private func refit() {
        guard let layout = layoutManager, let container = textContainer else { return }
        layout.ensureLayout(for: container)
        setFrameSize(NSSize(width: frame.width, height: 0))
        needsDisplay = true
        (enclosingScrollView as? FadeScroll)?.update()
        onChange?()
    }

    private var nearBottom: Bool {
        guard let scroll = enclosingScrollView else { return true }
        let y = scroll.contentView.bounds.maxY
        return frame.height - y < 80
    }

    func scrollToBottom() {
        guard let scroll = enclosingScrollView else { return }
        scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, frame.height - scroll.contentSize.height)))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    /// all the pieces anew
    func set(_ pieces: [NSAttributedString], stick: Bool = false) {
        let near = nearBottom
        segments = pieces
        let all = NSMutableAttributedString()
        for (i, p) in pieces.enumerated() {
            if i > 0 {
                var a = pieces[i - 1].length > 0 ? pieces[i - 1].attributes(at: pieces[i - 1].length - 1, effectiveRange: nil) : [:]
                a[.reSaid] = nil
                all.append(NSAttributedString(string: "\n", attributes: a))
            }
            all.append(p)
        }
        textStorage?.setAttributedString(all)
        refit()
        if stick || near { scrollToBottom() }
    }

    /// one piece changed (an answer coming)
    func update(_ i: Int, _ piece: NSAttributedString) {
        guard i < segments.count, let storage = textStorage else { return set(segments + [piece]) }
        let near = nearBottom
        var start = 0
        for j in 0..<i { start += segments[j].length + 1 }
        storage.replaceCharacters(in: NSRange(location: start, length: segments[i].length), with: piece)
        segments[i] = piece
        refit()
        if near { scrollToBottom() }
    }

    func append(_ piece: NSAttributedString, stick: Bool = true) {
        set(segments + [piece], stick: stick)
    }
}

// ── the line to type: no frame, a line under it; it grows with what is typed ──

final class InputBox: Flipped, NSTextViewDelegate {
    let text: InputText
    private let scroll = NSScrollView()
    var size: CGFloat = 14 { didSet { restyle() } }
    var lineHeight: CGFloat = 1.25
    var maxHeight: CGFloat = 300
    /// a key, before the line takes it: whether it was taken
    var onKey: ((NSEvent) -> Bool)?
    var onChange: (() -> Void)?
    var onHeight: (() -> Void)?
    var secure = false

    override init(frame: NSRect) {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        text = InputText(frame: NSRect(x: 0, y: 0, width: 100, height: 20), textContainer: container)
        super.init(frame: frame)
        text.box = self
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.minSize = .zero
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.drawsBackground = false
        text.isRichText = false
        text.allowsUndo = true
        text.textContainerInset = .zero
        text.insertionPointColor = Ink.text
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isAutomaticSpellingCorrectionEnabled = false
        text.isContinuousSpellCheckingEnabled = false
        text.isAutomaticLinkDetectionEnabled = false
        text.smartInsertDeleteEnabled = false
        text.selectedTextAttributes = [.backgroundColor: NSColor(white: 1, alpha: 0.22)]
        text.delegate = self
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.borderType = .noBorder
        scroll.documentView = text
        addSubview(scroll)
        restyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func restyle() {
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = size * lineHeight
        p.maximumLineHeight = size * lineHeight
        let attrs: [NSAttributedString.Key: Any] = [.font: Fonts.words(size), .foregroundColor: Ink.text, .paragraphStyle: p]
        text.typingAttributes = attrs
        text.font = Fonts.words(size)
        if let s = text.textStorage, s.length > 0 { s.setAttributes(attrs, range: NSRange(location: 0, length: s.length)) }
        needsLayout = true
    }

    var string: String {
        get { text.string }
        set {
            text.string = newValue
            restyle()
            text.setSelectedRange(NSRange(location: (newValue as NSString).length, length: 0))
            changed()
        }
    }

    /// how tall it is now: its lines (up to its most), the room above and under them, the line
    var height: CGFloat {
        guard let layout = text.layoutManager, let container = text.textContainer else { return 30 }
        layout.ensureLayout(for: container)
        let used = max(layout.usedRect(for: container).height, size * lineHeight)
        return min(used, maxHeight) + 4 + 8 + 3
    }

    override func layout() {
        super.layout()
        scroll.frame = NSRect(x: 0, y: 4, width: bounds.width, height: max(0, bounds.height - 14))
    }

    override func draw(_ dirtyRect: NSRect) {
        // the line under what is typed, a little bolder than a hairline, as bright as the side columns' dashes
        NSColor(white: 1, alpha: 0.25).setFill()
        NSRect(x: 0, y: bounds.height - 2, width: bounds.width, height: 2).fill()
    }

    func textDidChange(_ notification: Notification) { changed() }

    private func changed() {
        onChange?()
        onHeight?()
    }

    func focus() {
        window?.makeFirstResponder(text)
    }

    var focused: Bool { window?.firstResponder === text }

    /// the caret on the first line (↑ the commands before), or the last (↓)
    var caretOnFirstLine: Bool {
        let s = text.string as NSString
        return !s.substring(to: text.selectedRange().location).contains("\n")
    }

    var caretOnLastLine: Bool {
        let s = text.string as NSString
        let r = text.selectedRange()
        return !s.substring(from: r.location + r.length).contains("\n")
    }
}

final class InputText: NSTextView {
    weak var box: InputBox?

    override func keyDown(with event: NSEvent) {
        if !hasMarkedText(), box?.onKey?(event) == true { return }
        super.keyDown(with: event)
    }

    // pasted as words only
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
}

/// the conversation shown: its name at the top, in the middle
func titleLabel() -> NSTextField {
    let f = label("", Fonts.words(18), align: .center)
    f.lineBreakMode = .byTruncatingTail
    return f
}

/// "12 Nov, 14:05"
func when(_ ms: Double) -> String {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("d MMM HH:mm")
    return f.string(from: Date(timeIntervalSince1970: ms / 1000))
}

/// a line in the conversation: its words, its size, how it stands
func paragraph(_ text: String, font: NSFont, color: NSColor = Ink.text, align: NSTextAlignment = .left,
               lineHeight: CGFloat, before: CGFloat = 0, indentLeft: CGFloat = 0, indentRight: CGFloat = 0) -> NSMutableAttributedString {
    let p = NSMutableParagraphStyle()
    p.alignment = align
    p.minimumLineHeight = font.pointSize * lineHeight
    p.maximumLineHeight = font.pointSize * lineHeight
    p.paragraphSpacingBefore = before
    p.firstLineHeadIndent = indentLeft
    p.headIndent = indentLeft
    p.tailIndent = -indentRight
    p.lineBreakMode = .byWordWrapping
    return NSMutableAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: p])
}

// ── what was said, down the right column: a dash for each command or question ──

extension NSAttributedString.Key {
    /// a piece the user said (a command, a question): the right column's dashes are these
    static let reSaid = NSAttributedString.Key("ReTerm.said")
}

/// a piece marked as said by the user
func said(_ a: NSMutableAttributedString) -> NSMutableAttributedString {
    a.addAttribute(.reSaid, value: true, range: NSRange(location: 0, length: a.length))
    return a
}

/// A column of dashes, the one marked long and strong, each easing to its length; a click picks one. Many:
/// at most half the column is shown, the dashes beyond it fading out at its ends as a text's lines do, the
/// shown part gliding to keep the one marked in its middle (the wheel moves it too).
class DashColumn: Flipped, HintShaped {
    /// the dashes' words, for the pointer
    var words: [String] = [] { didSet { relaid(); changed?() } }
    var marked: Int? { didSet { if marked != oldValue { follow = true; ease(); changed?() } } }
    var pick: ((Int) -> Void)?
    /// a right click on a dash: its menu
    var menuFor: ((Int) -> NSMenu?)?
    /// the words or the one marked changed
    var changed: (() -> Void)?
    private var hover: Int? { didSet { if hover != oldValue { ease() } } }
    private var widths: [CGFloat] = []
    private var easing: Timer?
    private static let step: CGFloat = 16
    private static let fade: CGFloat = 28
    /// how far down the dashes the shown part is, and whether it keeps to the one marked
    private var offset: CGFloat = 0
    private var follow = true

    private var count: Int { words.count }
    private var full: CGFloat { CGFloat(count) * Self.step }
    /// the part shown: all of them, or half the column
    private var shownPart: NSRect {
        let h = min(full, bounds.height * 0.5)
        return NSRect(x: 0, y: (bounds.height - h) / 2, width: bounds.width, height: h)
    }
    private var most: CGFloat { max(0, full - shownPart.height) }
    private var goal: CGFloat {
        guard follow, let m = marked else { return min(max(0, offset), most) }
        return min(max(0, CGFloat(m) * Self.step + Self.step / 2 - shownPart.height / 2), most)
    }
    private func rect(_ i: Int) -> NSRect {
        NSRect(x: bounds.midX - 22, y: shownPart.minY + CGFloat(i) * Self.step - offset, width: 44, height: Self.step)
    }
    private func target(_ i: Int) -> CGFloat { i == marked ? 20 : hover == i ? 14 : 10 }

    var hintRect: NSRect {
        guard count > 0 else { return .zero }
        return NSRect(x: bounds.midX - 14, y: shownPart.minY, width: 28, height: shownPart.height)
    }

    private var laidSize = NSSize.zero
    override func layout() {
        super.layout()
        // only when its own size changed (the window gliding lays it out at every step)
        guard bounds.size != laidSize else { return }
        laidSize = bounds.size
        offset = goal
        relaid()
    }

    private func relaid() {
        if widths.count != count { widths = (0..<count).map(target) }
        offset = min(offset, most)
        tips()
        ease()
    }

    private func tips() {
        removeAllToolTips()
        for i in 0..<count where shownPart.contains(NSPoint(x: bounds.midX, y: rect(i).midY)) {
            addToolTip(rect(i).intersection(shownPart), owner: words[i] as NSString, userData: nil)
        }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    /// the dashes ease to their lengths, the shown part to the one marked
    private func ease() {
        if widths.count != count { widths = (0..<count).map(target) }
        guard easing == nil else { return }
        let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            var done = true
            for i in self.widths.indices {
                let goal = self.target(i), d = goal - self.widths[i]
                if abs(d) < 0.3 { self.widths[i] = goal } else { self.widths[i] += d * 0.18; done = false }
            }
            let d = self.goal - self.offset
            if abs(d) < 0.3 { if self.offset != self.goal { self.offset = self.goal; self.tips() } } else { self.offset += d * 0.15; done = false }
            self.needsDisplay = true
            if done { timer.invalidate(); self.easing = nil; self.tips() }
        }
        RunLoop.main.add(t, forMode: .common)
        easing = t
    }

    override func draw(_ dirtyRect: NSRect) {
        let w0 = shownPart
        for i in 0..<count {
            let y = rect(i).midY
            guard y > w0.minY - 1, y < w0.maxY + 1 else { continue }
            // fading out towards the ends of the part shown, where there are more beyond
            var k: CGFloat = 1
            if offset > 0.5 { k = min(k, (y - w0.minY) / Self.fade) }
            if offset < most - 0.5 { k = min(k, (w0.maxY - y) / Self.fade) }
            k = max(0, min(1, k))
            let w = i < widths.count ? widths[i] : target(i)
            let alpha: CGFloat = (i == marked ? 0.5 : hover == i ? 0.4 : 0.25) * k
            NSColor(white: 1, alpha: alpha).setFill()
            NSBezierPath(roundedRect: NSRect(x: bounds.midX - w / 2, y: y - 1, width: w, height: 2), xRadius: 1, yRadius: 1).fill()
        }
    }

    private func index(_ e: NSEvent) -> Int? {
        let p = convert(e.locationInWindow, from: nil)
        guard shownPart.contains(p) else { return nil }
        return (0..<count).first { rect($0).contains(p) }
    }

    /// the wheel over it moves the part shown (till another is marked)
    override func scrollWheel(with event: NSEvent) {
        guard most > 0 else { return super.scrollWheel(with: event) }
        follow = false
        offset = min(max(0, offset - event.scrollingDeltaY), most)
        tips()
    }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with event: NSEvent) { hover = index(event) }
    override func mouseExited(with event: NSEvent) { hover = nil }
    override func resetCursorRects() {
        for i in 0..<count {
            let r = rect(i).intersection(shownPart)
            if !r.isEmpty { addCursorRect(r, cursor: .pointingHand) }
        }
    }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if let i = index(event) { pick?(i) } }
    override func menu(for event: NSEvent) -> NSMenu? { index(event).flatMap { menuFor?($0) } }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Where each command said is in the conversation, and which is in sight: what the commands' list (⌘H) shows.
/// Going to one glides the conversation to it.
final class TurnDashes: DashColumn {
    weak var transcript: Transcript? {
        didSet {
            if let old = oldValue?.enclosingScrollView?.contentView { NotificationCenter.default.removeObserver(self, name: NSView.boundsDidChangeNotification, object: old) }
            guard let clip = transcript?.enclosingScrollView?.contentView else { return }
            clip.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: clip)
        }
    }
    /// where each said piece starts in the conversation (its y)
    private var tops: [CGFloat] = []
    /// the one clicked, and where that left the conversation: it stays the one shown till scrolled elsewhere
    /// (the last ones can't come up to the top, there being nothing under them)
    private var picked: (index: Int, y: CGFloat)?
    /// the conversation gliding to the one clicked
    private var glide: Timer?

    override init(frame: NSRect) {
        super.init(frame: frame)
        pick = { [weak self] i in self?.go(i) }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// read anew a moment after the last change (an answer coming, the window resized), once
    private var soon: DispatchWorkItem?
    func refreshSoon() {
        soon?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        soon = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    /// the transcript changed: the turns read anew
    func refresh() {
        guard let t = transcript, let storage = t.textStorage, let layout = t.layoutManager, let container = t.textContainer else {
            tops = []; words = []; return
        }
        layout.ensureLayout(for: container)
        var ys: [CGFloat] = [], ws: [String] = []
        storage.enumerateAttribute(.reSaid, in: NSRange(location: 0, length: storage.length)) { v, r, _ in
            guard v != nil, r.length > 0 else { return }
            let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: r.location, length: 1), actualCharacterRange: nil)
            let rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
            ys.append(rect.minY + t.textContainerOrigin.y)
            ws.append(String(storage.attributedSubstring(from: r).string.prefix(60)))
        }
        tops = ys
        if ws != words { words = ws }
        scrolled()
    }

    @objc private func scrolled() {
        guard let clip = transcript?.enclosingScrollView?.contentView, let t = transcript else { return }
        let seen = clip.bounds
        var now: Int?
        if let p = picked, p.index < tops.count, glide != nil || abs(seen.minY - p.y) < 2 {
            now = p.index
        } else {
            picked = nil
            if seen.maxY >= t.frame.height - 2 {
                // at the bottom: the last one said
                now = tops.indices.last
            } else {
                // else the last one said at or above the top of what is seen
                now = tops.lastIndex { $0 <= seen.minY + 40 } ?? (tops.isEmpty ? nil : 0)
            }
        }
        marked = now
    }

    /// to a turn, gliding, slow at both ends
    func go(_ i: Int) {
        guard let t = transcript, let scroll = t.enclosingScrollView, i < tops.count else { return }
        let clip = scroll.contentView
        let y = max(0, min(tops[i] - 24, t.frame.height - scroll.contentSize.height))
        picked = (i, y)
        marked = i
        glide?.invalidate()
        let from = clip.bounds.minY
        let start = CACurrentMediaTime(), length = 0.45
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
            let k = min(1, (CACurrentMediaTime() - start) / length)
            let e = k < 0.5 ? 4 * k * k * k : 1 - pow(-2 * k + 2, 3) / 2
            clip.scroll(to: NSPoint(x: 0, y: from + (y - from) * CGFloat(e)))
            scroll.reflectScrolledClipView(clip)
            (scroll as? FadeScroll)?.update()
            guard k >= 1 else { return }
            timer.invalidate()
            guard let self else { return }
            self.glide = nil
            self.picked = (i, clip.bounds.minY)
            self.scrolled()
        }
        RunLoop.main.add(timer, forMode: .common)
        glide = timer
    }
}
