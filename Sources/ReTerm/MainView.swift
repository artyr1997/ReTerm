import AppKit

// ReTerm: two ways to talk, as the other Re apps have their side buttons: TERM the shell, CHAT an LLM (claude,
// codex). Each goes on while the other is shown. NOVA: a new conversation in the one shown (⌘K). FULL: the
// one shown has the whole window, the buttons go (⌘⇧F back).

/// one of the two: laid out in the area between the side buttons, the history on its left
class ModePage: Flipped {
    weak var main: MainView?
    /// where the conversation is, and how wide its history (0: none)
    var area: NSRect = .zero
    var list: CGFloat = 0
    var small = false
    /// FULL: the conversation alone, nothing round it
    var bare = false
    /// a program running in it, its keys its own (Esc too)
    var busy: Bool { false }
    /// the line to type, for a key typed anywhere
    var input: InputBox? { nil }

    var active = false {
        didSet {
            isHidden = !active
            if active && !oldValue { shown() }
        }
    }

    /// the window opened: what it starts (the shell…)
    func start() {}
    /// shown: the keys are its
    func shown() {}
    func key(_ e: NSEvent) -> Bool { false }
    /// the window goes: what is kept, kept
    func leave() {}
    /// the window has gone: what it started ends
    func end() {}
    func focusChanged(_ focused: Bool) {}

    /// the name of the conversation shown, at the top
    let title = titleLabel()
    /// a small window (no side buttons): the mode's name at the top, as ReNote's space's
    let modeName = label("", Fonts.buttons(12))
    /// a small window: a search over the history, on top of it
    let search = Field(size: 18, align: .left)
    /// TERM, CHAT
    var modeWord: String { "" }
    /// the history the search looks through
    var historyList: HistoryList? { nil }
    /// NOVA (⌘K): a new conversation
    func nova() {}

    /// the mode's choices (TERM: the shell, CHAT: the program) down the left column, the chosen one's name
    /// at the window's foot
    let choices = ChoiceDashes()
    /// what was said, down the right column: a dash each, a click goes back to it
    let turns = TurnDashes()
    /// the conversation the turns are read from
    var transcript: Transcript? { nil }
    let foot = NSTextField(labelWithString: "")
    /// what the foot says a moment instead (how to install one not installed)
    private var flash: String?
    private var flashTimer: Timer?
    /// after the chosen one's name at the foot (CHAT: ⋯ while an answer comes)
    var footStatus: String { "" }

    func setChoices(_ items: [Choice], chosen: String) {
        // in the order they were moved into (⌘⇧↑ / ⌘⇧↓), the ones never moved after, as they came
        let order = UserDefaults.standard.stringArray(forKey: choiceOrderKey) ?? []
        choices.items = items.enumerated().sorted { a, b in
            let x = order.firstIndex(of: a.element.id) ?? order.count + a.offset
            let y = order.firstIndex(of: b.element.id) ?? order.count + b.offset
            return x < y
        }.map(\.element)
        choices.chosen = chosen
        window?.invalidateCursorRects(for: choices)
        drawFoot()
    }

    private var choiceOrderKey: String { "choiceOrder." + String(describing: type(of: self)) }

    /// ⌘⇧↑ / ⌘⇧↓: the chosen one traded with the one above / below it, the order kept
    func moveChoice(_ d: Int) {
        var items = choices.items
        guard let at = items.firstIndex(where: { $0.id == choices.chosen }), items.indices.contains(at + d) else { return }
        items.swapAt(at, at + d)
        UserDefaults.standard.set(items.map(\.id), forKey: choiceOrderKey)
        choices.items = items
    }

    /// one not installed chosen: how to install it, at the foot a moment
    func sayNotInstalled(_ c: Choice) {
        flash = c.hint.isEmpty ? "\(c.name) · not installed" : "\(c.name) · not installed: \(c.hint)"
        flashTimer?.invalidate()
        flashTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            self?.flash = nil
            self?.drawFoot()
        }
        drawFoot()
    }

    func drawFoot() {
        let text: String
        if let flash {
            text = flash
        } else if let c = choices.items.first(where: { $0.id == choices.chosen }) {
            text = c.name + footStatus
        } else {
            text = ""
        }
        foot.attributedStringValue = attributed(text, Fonts.words(16), Ink.text, align: .center)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        search.placeholder = "Search"
        search.onChange = { [weak self] in self?.historyList?.query = self?.search.stringValue ?? "" }
        addSubview(modeName)
        addSubview(search)
        foot.lineBreakMode = .byTruncatingTail
        addSubview(choices)
        addSubview(turns)
        addSubview(foot)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// the history's place: on the left; in a small window under the search
    var historyFrame: NSRect {
        Spacing.side(small ? NSRect(x: area.minX, y: area.minY + 48, width: max(0, list - 12), height: max(0, area.height - 48))
                           : NSRect(x: area.minX, y: area.minY, width: max(0, list - 40), height: area.height), bounds.width)
    }

    /// where the conversation goes: right of the history; in a small window under its name
    var column: NSRect {
        let top: CGFloat = small ? 40 : 0
        return Spacing.side(NSRect(x: area.minX + list, y: area.minY + top, width: max(0, area.width - list), height: max(0, area.height - top)), bounds.width)
    }

    func layoutTitle() {
        Hints.mark(choices, "\(modeWord.isEmpty ? "Choices" : modeWord)", "What talks here: a dash each, the chosen one longer. A click picks another.")
        Hints.mark(title, "Title", "The conversation shown.")
        Hints.mark(foot, "Chosen", "The one chosen, and how it is going.")
        Hints.mark(turns, "Said", "A dash for each \(modeWord == "TERM" ? "command" : "question"), the one in sight longer. A click goes back to it.")
        let W = bounds.width, H = bounds.height
        // the choices on the left buttons' column, between TERM and CHAT (as ReSurf's tabs); the foot at the
        // window's foot, on the line the bottom buttons' feet stand on (in a small window, near the bottom edge)
        let colTop = Spacing.innerTop(H) + 135
        choices.frame = Spacing.side(NSRect(x: Spacing.column(W) - 29, y: colTop, width: 58, height: max(0, H - 2 * colTop)), W)
        choices.isHidden = small || bare
        turns.frame = Spacing.side(NSRect(x: W - Spacing.column(W) - 29, y: colTop, width: 58, height: max(0, H - 2 * colTop)), W)
        turns.isHidden = small || bare
        if turns.transcript !== transcript {
            turns.transcript = transcript
            transcript?.onChange = { [weak self] in self?.turns.refreshSoon() }
        }
        // the conversation's place may have changed with the window: where each turn stands, anew, once it
        // stands still (not at each step of its gliding: the app must answer the tiling at once)
        turns.refreshSoon()
        title.isHidden = bare
        foot.isHidden = bare
        let footY = small ? H - 34 : Spacing.footLine(H) - 12
        foot.frame = NSRect(x: W * 0.25, y: footY, width: W * 0.5, height: 24)
        modeName.attributedStringValue = attributed(t(modeWord), Fonts.buttons(12), NSColor(white: 1, alpha: 0.48), kern: 3.6, align: .center)
        modeName.isHidden = !small
        // (the history's search: none, the history being on the left only in a large window)
        search.isHidden = true
        if search.isHidden && !search.stringValue.isEmpty {
            search.stringValue = ""
            historyList?.query = ""
        }
        historyList?.large = small
        if small {
            modeName.frame = NSRect(x: 0, y: 16, width: W, height: 18)
            search.frame = NSRect(x: area.minX + 8, y: area.minY, width: max(0, list - 12 - 8), height: 32)
            title.frame = NSRect(x: area.minX + list, y: area.minY, width: max(0, area.width - list), height: 28)
        } else {
            let maxW = W * 0.5
            // on the title's line (at the foot, traded with the foot's: ⌃⌥↑ / ↓)
            title.frame = NSRect(x: (W - maxW) / 2, y: Spacing.titleLine(H) - 16, width: maxW, height: 32)
        }
    }
}

final class MainView: Flipped {
    let term = TermPage()
    let chat = ChatPage()
    private var pages: [String: ModePage] { ["term": term, "chat": chat] }

    private let termButton = SideButton("TERM") {}
    private let novaButton = SideButton("NOVA") {}
    private let chatButton = SideButton("CHAT") {}
    private let fullButton = SideButton("FULL") {}
    private let marks = Marks()
    private let strip = DragStrip()

    private(set) var mode = "term"
    private(set) var full = false
    var pinned = false { didSet { marks.pinned = pinned } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        if let saved = Saved.json("view") as? [String: Any] {
            if let m = saved["mode"] as? String, ["term", "chat"].contains(m) { mode = m }
            full = saved["full"] as? Bool ?? false
        }
        for page in [term, chat] {
            page.main = self
            page.autoresizingMask = [.width, .height]
            page.isHidden = true
            addSubview(page)
        }
        termButton.action = { [weak self] in self?.show("term") }
        termButton.title = "Terminal (⌘⇧T)"
        novaButton.action = { [weak self] in self?.page?.nova() }
        novaButton.title = "New conversation (⌘K)"
        chatButton.action = { [weak self] in self?.show("chat") }
        chatButton.title = "LLM (⌘⇧C)"
        fullButton.action = { [weak self] in self?.toggleFull() }
        fullButton.title = "The conversation alone (⌘⇧F, Esc back)"
        [termButton, novaButton, chatButton, fullButton].forEach(addSubview)
        addSubview(strip)
        addSubview(marks)
    }

    required init?(coder: NSCoder) { fatalError() }

    func start() {
        for page in [term, chat] { page.start(); tick("started \(type(of: page))") }
        show(mode)
    }

    func show(_ m: String) {
        mode = m
        for (name, page) in pages { page.active = name == m }
        termButton.chosen = m == "term"
        chatButton.chosen = m == "chat"
        keep()
    }

    func toggleFull() {
        full.toggle()
        fullButton.chosen = full
        keep()
        needsLayout = true
    }

    private func keep() {
        Saved.setJSON("view", ["mode": mode, "full": full])
    }

    var page: ModePage? { pages[mode] }

    func leave() { for p in [term, chat] { p.leave() } }
    func end() { for p in [term, chat] { p.end() } }

    func focusChanged(_ focused: Bool) {
        marks.focused = focused
        for p in [term, chat] { p.focusChanged(focused) }
    }

    // ── laid out: the area between the side buttons, or the whole window (FULL, or a small window) ──

    override func layout() {
        super.layout()
        let W = bounds.width, H = bounds.height
        let small = W < 760 || H < 560
        // FULL: the conversation alone, no history, side buttons, choices, title or foot
        // a small window: the conversation alone, no history
        let list: CGFloat = full || small ? 0 : min(300, max(190, W * 0.24))
        let area: NSRect
        if small && !full {
            area = NSRect(x: 36, y: 48, width: max(0, W - 36 - 24), height: max(0, H - 48 - 44))
        } else if small {
            area = NSRect(x: 34, y: 36, width: max(0, W - 34 - 30), height: max(0, H - 36 - 22))
        } else {
            // as far from the buttons' columns as they are from the edges (narrower still if the window is wide)
            let side = max(Spacing.inner(W), W * 0.5 - 380 - list / 2)
            let top = Spacing.innerTop(H)
            area = NSRect(x: side, y: top, width: max(0, W - side * 2), height: max(0, H - top * 2))
        }
        for p in [term, chat] {
            p.area = area
            p.list = list
            p.small = small
            p.bare = full
            p.frame = bounds
            p.needsLayout = true
        }
        fullButton.chosen = full
        for (b, c) in [(termButton, Corner.topLeft), (novaButton, .topRight), (chatButton, .bottomLeft), (fullButton, .bottomRight)] {
            let h = CGFloat(b.shown.count) * SideButton.advance + SideButton.size * 0.55
            b.top = true
            let left = c == .topLeft || c == .bottomLeft
            b.frame = Spacing.button(width: SideButton.width, height: h, left: left, top: c == .topLeft || c == .topRight, W, H)
            // FULL: none (Esc or ⌘⇧F bring them back)
            b.isHidden = small || full
        }
        strip.frame = NSRect(x: 0, y: 0, width: W, height: 28)
        marks.frame = NSRect(x: 14, y: 14, width: 13, height: 40)
    }

    // ── keys ──

    func key(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .control, .option, .shift])
        if mods == [.command, .shift] {
            switch e.keyCode {
            case 17: show("term"); return true
            case 8: show("chat"); return true
            case 3: toggleFull(); return true
            case 126: page?.moveChoice(-1); return true
            case 125: page?.moveChoice(1); return true
            default: break
            }
        }
        if mods == .command && e.keyCode == 45 { // ⌘N: another window
            (NSApp.delegate as? AppDelegate)?.newWindow(from: window)
            return true
        }
        if mods == .command && e.keyCode == 13 { // ⌘W: this one closes, its shell with it
            window?.close()
            return true
        }
        // FULL: Esc brings the rest back (while a program runs in the shell, Esc is the program's)
        if full, e.keyCode == 53, mods.isEmpty, !(page?.busy ?? false) { toggleFull(); return true }
        if let page, page.key(e) { return true }
        // typing anywhere goes to the line
        if mods.subtracting(.shift).isEmpty, let input = page?.input, !(window?.firstResponder is NSTextView),
           !(window?.firstResponder is TerminalScreen), let chars = e.characters, !chars.isEmpty, e.keyCode != 53 {
            input.focus()
            input.text.keyDown(with: e)
            return true
        }
        return false
    }
}
