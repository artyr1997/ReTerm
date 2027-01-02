import AppKit

// ReTerm: the shell (zsh) as a conversation, in tabs as ReSurf's. Favourite tabs run down the left column, the
// others down the right one, a dash each; every tab is a shell of its own, its commands and answers kept between
// launches. FAVO (⇧⌘D) makes the tab a favourite, NOVA (⌘T) opens a new one, INFO (⇧⌘I) says what is what, FULL
// (⇧⌘F) gives the terminal the whole window, the buttons gone (Esc back). ⌘H: the commands typed in the tab, down
// its left side, a click going back to one.

/// the tab's page: laid out in the area between the side buttons, its commands on its left (⌘H)
class ModePage: Flipped {
    weak var main: MainView?
    /// where the conversation is, and how wide its commands' list (0: none)
    var area: NSRect = .zero
    /// the commands' list's width (0: not shown), and how far the line between it and the conversation keeps from each
    var list: CGFloat = 0
    var gap: CGFloat = 20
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
    /// the commands' list (⌘H)
    var historyList: HistoryList? { nil }

    /// where each command is in the conversation, read from it (not shown: the list on the left shows them)
    let turns = TurnDashes()
    /// the conversation the commands are read from
    var transcript: Transcript? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        turns.isHidden = true
        addSubview(turns)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// the commands' place: on the left of the area
    var historyFrame: NSRect {
        Spacing.side(NSRect(x: area.minX, y: area.minY, width: max(0, list), height: area.height), bounds.width)
    }

    /// where the line between them stands
    var lineX: CGFloat { area.minX + list + gap }

    /// where the conversation goes: right of the commands' list, beyond the line
    var column: NSRect {
        let room = list > 0 ? list + 2 * gap : 0
        return Spacing.side(NSRect(x: area.minX + room, y: area.minY, width: max(0, area.width - room), height: area.height), bounds.width)
    }

    func layoutTitle() {
        Hints.mark(title, "Title", "The folder the shell is in.")
        let W = bounds.width, H = bounds.height
        turns.frame = NSRect(x: 0, y: 0, width: 58, height: max(0, H))
        if turns.transcript !== transcript {
            turns.transcript = transcript
            transcript?.onChange = { [weak self] in self?.turns.refreshSoon() }
        }
        // the conversation's place may have changed with the window: where each command stands, anew, once it
        // stands still (not at each step of its gliding: the app must answer the tiling at once)
        turns.refreshSoon()
        title.isHidden = bare
        let maxW = W * (small ? 0.8 : 0.5)
        // on the title's line (at the foot, traded with the foot's: ⌃⌥↑ / ↓)
        let y = small ? 14 : Spacing.titleLine(H) - 16
        title.frame = NSRect(x: (W - maxW) / 2, y: y, width: maxW, height: 32)
    }
}

/// a tab: its shell's page once it has been looked at, the window it is in, its place in its column
final class Tab {
    let id: Double
    var favorite: Bool
    var page: TermPage?
    /// the window's view its page is in now
    weak var holder: MainView?

    init(id: Double, favorite: Bool) {
        self.id = id
        self.favorite = favorite
    }
}

/// The tabs, every window's the same: each window shows them all down its columns and one of them; a tab
/// taken up in another window moves there, its shell with it. Kept between launches.
enum Tabs {
    static var all: [Tab] = []
    static let changed = Notification.Name("ReTerm.tabs")
    private static var loaded = false
    /// the one shown last (where the app opens again)
    static var last: Double?

    static func load() {
        guard !loaded else { return }
        loaded = true
        let sessions = (Saved.json("sessions") as? [[String: Any]]) ?? []
        let said = Set(sessions.compactMap { $0["id"] as? Double })
        if let saved = Saved.json("tabs") as? [String: Any] {
            last = saved["active"] as? Double
            all = ((saved["tabs"] as? [[String: Any]]) ?? []).compactMap { d in
                (d["id"] as? Double).map { Tab(id: $0, favorite: d["favorite"] as? Bool ?? false) }
            }
            // a tab that never said anything, not a favourite, is not kept (but the one shown last)
            all.removeAll { !$0.favorite && !said.contains($0.id) && $0.id != last }
        } else {
            // the sessions kept before there were tabs: each a tab, the oldest at the top
            all = said.sorted().map { Tab(id: $0, favorite: false) }
            last = all.last?.id
        }
    }

    static func keep() {
        var d: [String: Any] = ["tabs": all.map { ["id": $0.id, "favorite": $0.favorite] }]
        if let last { d["active"] = last }
        Saved.setJSON("tabs", d)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static func tab(_ id: Double?) -> Tab? { all.first { $0.id == id } }
}

final class MainView: Flipped {
    /// the first window opens on the tab shown last; those ⌘N opens on a new one
    private let isMain: Bool
    private static var mainTaken = false

    private var tabs: [Tab] { Tabs.all }
    private var active: Double?
    private var favorites: [Tab] { tabs.filter(\.favorite) }
    private var others: [Tab] { tabs.filter { !$0.favorite } }
    var current: Tab? { tabs.first { $0.id == active } }
    var page: TermPage? { current?.page }

    private let favo = SideButton("FAVO") {}
    private let novaButton = SideButton("NOVA") {}
    private let info = SideButton("INFO") {}
    private let fullButton = SideButton("FULL") {}
    private let left = DashColumn()
    private let right = DashColumn()
    private let marks = Marks()
    private let strip = DragStrip()
    /// ⌘H: the line between the commands and the conversation, left of the middle until it is moved
    private lazy var columnLine: ColumnLine = {
        let l = ColumnLine(key: "columnLine", plain: 0.36)
        l.onMove = { [weak self] in self?.needsLayout = true }
        return l
    }()
    private var popup: Popup?

    private(set) var full = false
    /// ⌘H: the tab's commands down its left side
    private(set) var commandsShown = false
    var pinned = false { didSet { marks.pinned = pinned } }

    override init(frame: NSRect) {
        isMain = !Self.mainTaken
        Self.mainTaken = true
        super.init(frame: frame)
        if let saved = Saved.json("view") as? [String: Any] {
            full = saved["full"] as? Bool ?? false
            commandsShown = saved["commands"] as? Bool ?? false
        }
        favo.action = { [weak self] in self?.toggleFavorite(self?.active) }
        favo.title = "Favourite (⇧⌘D)"
        novaButton.action = { [weak self] in self?.newTab() }
        novaButton.title = "New tab (⌘T)"
        info.action = { [weak self] in self?.openInfo() }
        info.title = "Info (⇧⌘I)"
        fullButton.action = { [weak self] in self?.toggleFull() }
        fullButton.title = "The terminal fills the window (⇧⌘F, Esc back)"
        [favo, novaButton, info, fullButton].forEach(addSubview)
        Hints.mark(left, "Favourites", "Your favourite tabs, a dash each, the one shown longer. A click shows one; ⇧⌘D makes the tab a favourite.")
        Hints.mark(right, "Tabs", "Your other tabs, each a shell of its own, kept. A click shows one; ⌘T a new one, ⇧↑ ⇧↓ the one above, below.")
        left.pick = { [weak self] i in self?.pickIn(favorite: true, i) }
        right.pick = { [weak self] i in self?.pickIn(favorite: false, i) }
        left.menuFor = { [weak self] i in self?.menu(favorite: true, i) }
        right.menuFor = { [weak self] i in self?.menu(favorite: false, i) }
        addSubview(left)
        addSubview(right)
        addSubview(strip)
        addSubview(marks)
        NotificationCenter.default.addObserver(forName: Tabs.changed, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
    }

    required init?(coder: NSCoder) { fatalError() }

    // ── at the start, and kept ──

    func start() {
        Tabs.load()
        if isMain, let a = Tabs.last, Tabs.tab(a) != nil { activate(a) } else { newTab() }
    }

    private func keep() {
        Saved.setJSON("view", ["full": full, "commands": commandsShown])
        Tabs.last = active
        Tabs.keep()
    }

    // ── the tabs ──

    /// a tab shown: its shell started the first time it is looked at; shown in another window, it comes here
    /// (that window shows another)
    func activate(_ id: Double) {
        guard let tab = Tabs.tab(id) else { return }
        closePopup()
        if let other = tab.holder, other !== self { other.giveUp(tab) }
        active = id
        let page: TermPage
        if let p = tab.page {
            page = p
            if p.superview !== self {
                p.removeFromSuperview()
                p.main = self
                addSubview(p, positioned: .below, relativeTo: favo)
            }
        } else {
            page = makePage(tab)
        }
        tab.holder = self
        for t in tabs where t !== tab && t.holder === self { t.page?.active = false }
        layoutPages()
        page.active = false
        page.active = true
        keep()
    }

    /// this window's tab taken up in another one: here the one next to it not shown elsewhere, or a new one
    private func giveUp(_ tab: Tab) {
        tab.page?.active = false
        tab.holder = nil
        guard active == tab.id else { return }
        active = nil
        let order = favorites + others
        let at = order.firstIndex { $0 === tab } ?? 0
        let free = order.indices.sorted { abs($0 - at) < abs($1 - at) }.map { order[$0] }.first { $0 !== tab && ($0.holder == nil || $0.holder === self) }
        if let free { activate(free.id) } else { newTab() }
    }

    private func makePage(_ tab: Tab) -> TermPage {
        let session = ((Saved.json("sessions") as? [[String: Any]]) ?? []).first { ($0["id"] as? Double) == tab.id }
        let page = TermPage(id: tab.id, session: session, keeps: true)
        page.main = self
        page.autoresizingMask = [.width, .height]
        page.isHidden = true
        page.onTitle = { NotificationCenter.default.post(name: Tabs.changed, object: nil) }
        page.onEnded = { [weak tab] in
            // its shell ended (exit): the tab closes
            guard let tab else { return }
            (tab.holder ?? (NSApp.keyWindow as? TermWindow)?.main)?.closeTab(tab.id)
        }
        addSubview(page, positioned: .below, relativeTo: favo)
        tab.page = page
        layoutPages()
        page.start()
        return page
    }

    /// NOVA (⌘T, ⌘K): a new tab at the foot of the right column, its shell in the home folder
    func newTab() {
        let id = max(Date().timeIntervalSince1970 * 1000, (tabs.map(\.id).max() ?? 0) + 1)
        Tabs.all.append(Tab(id: id, favorite: false))
        activate(id)
    }

    /// ⇧⌘W: the tab's shell ends. Another tab goes (what it said forgotten); a favourite stays, what it said
    /// kept, its shell starting again when it is next looked at.
    func closeTab(_ id: Double?, remove: Bool = false) {
        guard let tab = Tabs.tab(id) else { return }
        // shown in another window: that one shows another
        if let other = tab.holder, other !== self { return other.closeTab(id, remove: remove) }
        let list = tab.favorite ? favorites : others
        let at = list.firstIndex { $0 === tab } ?? 0
        let free = { (t: Tab?) in t.flatMap { $0.holder == nil || $0.holder === self ? $0 : nil } }
        let neighbour = free(at + 1 < list.count ? list[at + 1] : nil) ?? free(at > 0 ? list[at - 1] : nil)
        if let page = tab.page {
            if tab.favorite && !remove { page.leave() }
            page.end()
            page.removeFromSuperview()
            tab.page = nil
        }
        tab.holder = nil
        if !tab.favorite || remove {
            Tabs.all.removeAll { $0 === tab }
            Saved.setJSON("sessions", ((Saved.json("sessions") as? [[String: Any]]) ?? []).filter { ($0["id"] as? Double) != tab.id })
        }
        if active == tab.id {
            active = nil
            let other = (tab.favorite ? others : favorites).last { $0.holder == nil }
            if let n = neighbour ?? other { activate(n.id) } else { newTab() }
        }
        keep()
    }

    func toggleFavorite(_ id: Double?) {
        guard let tab = Tabs.tab(id) else { return }
        tab.favorite.toggle()
        keep()
    }

    /// ⇧↑ / ⇧↓, ⌃Tab: the tab above / below, the favourites first, round the end
    func cycle(_ d: Int) {
        let order = favorites + others
        guard !order.isEmpty else { return }
        let at = order.firstIndex { $0.id == active }
        let next = at.map { ($0 + d + order.count) % order.count } ?? (d > 0 ? 0 : order.count - 1)
        activate(order[next].id)
    }

    private var lastIn: [Bool: Double] = [:]

    /// ⇧← / ⇧→: the favourites' column, or the others'
    private func toColumn(favorite: Bool) {
        let list = favorite ? favorites : others
        guard let first = list.first else { return }
        activate((list.first { $0.id == lastIn[favorite] } ?? first).id)
    }

    /// ⇧⌘↑ / ⇧⌘↓: the tab traded with the one above / below it in its column
    func moveTab(_ d: Int) {
        guard let c = current else { return }
        let column = tabs.indices.filter { tabs[$0].favorite == c.favorite }
        guard let at = column.firstIndex(where: { tabs[$0].id == c.id }), column.indices.contains(at + d) else { return }
        Tabs.all.swapAt(column[at], column[at + d])
        keep()
    }

    private func pickIn(favorite: Bool, _ i: Int) {
        let list = favorite ? favorites : others
        if list.indices.contains(i) { activate(list[i].id) }
    }

    /// a right click on a dash
    private func menu(favorite: Bool, _ i: Int) -> NSMenu? {
        let list = favorite ? favorites : others
        guard list.indices.contains(i) else { return nil }
        let tab = list[i]
        let menu = NSMenu()
        func item(_ title: String, _ run: @escaping () -> Void) {
            let m = NSMenuItem(title: tx(title), action: #selector(Do.fire(_:)), keyEquivalent: "")
            let target = Do(run)
            m.target = target
            m.representedObject = target
            menu.addItem(m)
        }
        item("Open") { [weak self] in self?.activate(tab.id) }
        item(tab.favorite ? "Remove from favourites" : "Add to favourites") { [weak self] in self?.toggleFavorite(tab.id) }
        item("Close") { [weak self] in self?.closeTab(tab.id) }
        if tab.favorite { item("Remove") { [weak self] in self?.closeTab(tab.id, remove: true) } }
        return menu
    }

    private func name(_ tab: Tab) -> String {
        if let p = tab.page { return p.tabTitle }
        let session = ((Saved.json("sessions") as? [[String: Any]]) ?? []).first { ($0["id"] as? Double) == tab.id }
        return TermPage.title(of: session)
    }

    /// the dashes, FAVO, the title anew
    func refresh() {
        if let c = current { lastIn[c.favorite] = c.id }
        let names = Dictionary(uniqueKeysWithValues: tabs.map { ($0.id, name($0)) })
        left.words = favorites.map { names[$0.id] ?? "" }
        left.marked = favorites.firstIndex { $0.id == active }
        right.words = others.map { names[$0.id] ?? "" }
        right.marked = others.firstIndex { $0.id == active }
        favo.chosen = current?.favorite ?? false
    }

    func toggleFull() {
        full.toggle()
        fullButton.chosen = full
        keep()
        needsLayout = true
    }

    /// ⌘H: the tab's commands down its left side, or the conversation over the whole area
    func toggleCommands() {
        commandsShown.toggle()
        keep()
        needsLayout = true
    }

    /// this window's tabs: what they said kept; their shells end with the window (the tabs stay, to go on with)
    func leave() { tabs.filter { $0.holder === self }.forEach { $0.page?.leave() } }
    func end() {
        for t in tabs where t.holder === self {
            t.page?.end()
            t.page?.removeFromSuperview()
            t.page = nil
            t.holder = nil
        }
    }

    func focusChanged(_ focused: Bool) {
        marks.focused = focused
        page?.focusChanged(focused)
    }

    // ── INFO ──

    func openInfo() {
        if popup != nil { return closePopup() }
        let n = tabs.count, f = favorites.count
        let commands = page?.commandCount ?? 0
        let shortcuts: [(String, String)] = [
            ("⌘ T", "New tab"), ("⇧ ⌘ W", "Close tab"), ("⇧ ⌘ D", "Favourite"),
            ("⇧ ↑ / ⇧ ↓", "Previous / next tab"), ("⇧ ← / ⇧ →", "Favourites / other tabs"), ("⌃ Tab", "Next tab"),
            ("⇧ ⌘ ↑ / ⇧ ⌘ ↓", "Move the tab"), ("⌘ H", "The tab's commands"), ("⇧ ⌘ F", "Terminal fills the window"),
            ("↑ / ↓", "Commands before"), ("Tab", "Complete"), ("⌃ C", "Stop"), ("⌃ L", "Clear the tab"),
            ("⌘ = / ⌘ - / ⌘ 0", "Text size"), ("⌘ N", "New window"), ("⇧ ⌘ I", "Info"), ("Right click", "Tab actions"),
        ]
        let rows = shortcuts.map { k, d -> [NSView] in
            [label(tx(k), Fonts.buttons(13), NSColor(white: 1, alpha: 0.8 * 0.85), kern: 1.3, align: .right),
             label(tx(d), Fonts.words(13), NSColor(white: 1, alpha: 0.8 * 0.7))]
        }
        let grid = NSGridView(views: rows)
        grid.columnSpacing = 24
        grid.rowSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        let views: [NSView] = [
            heading("RE:TERM"), divider(),
            wrapping("\(n) \(n == 1 ? "tab" : "tabs") · \(f) \(f == 1 ? "favourite" : "favourites") · \(commands) \(commands == 1 ? "command" : "commands") in this one", Fonts.words(16)),
            divider(), grid, divider(),
            label(tx("zsh · your own files read · each tab kept"), Fonts.words(13), NSColor(white: 1, alpha: 0.8 * 0.55), kern: 1.95),
        ]
        let p = Popup(content: stack(views, spacing: 24, center: true), modal: true)
        p.onClose = { [weak self] in self?.closePopup() }
        p.frame = bounds
        p.autoresizingMask = [.width, .height]
        addSubview(p, positioned: .below, relativeTo: strip)
        popup = p
        info.chosen = true
        window?.makeFirstResponder(self)
    }

    func closePopup() {
        guard let p = popup else { return }
        p.removeFromSuperview()
        popup = nil
        info.chosen = false
        page?.shown()
    }

    // ── laid out: the area between the side buttons, or the whole window (FULL, or a small window) ──

    private func layoutPages() {
        let W = bounds.width, H = bounds.height
        let small = W < 760 || H < 560
        let shown = !(full || small || !commandsShown)
        var list: CGFloat = 0, gap: CGFloat = 20
        let area: NSRect
        if shown {
            // ⌘H: the commands from the side column's dashes to the line (left of the middle until it is moved), the
            // conversation from the line to the other side's, each as far from the line as from its edge
            let edge = Spacing.column(W) + 29
            gap = max(28, (W / 2 - edge) * 0.1)
            let line = columnLine.x(W, from: edge, to: W - edge, least: 2 * gap + 140)
            let top = Spacing.innerTop(H)
            area = NSRect(x: edge + gap, y: top, width: max(0, W - 2 * (edge + gap)), height: max(0, H - top * 2))
            list = max(0, line - edge - 2 * gap)
        } else if full {
            // the terminal across the whole window, its foot (the input) where it stands out of FULL: wider, not lower
            let foot = small ? H - 44 : H - Spacing.innerTop(H)
            area = NSRect(x: 40, y: 40, width: max(0, W - 80), height: max(0, foot - 40))
        } else if small {
            area = NSRect(x: 36, y: 48, width: max(0, W - 36 - 24), height: max(0, H - 48 - 44))
        } else {
            // as far from the buttons' columns as they are from the edges (narrower still if the window is wide)
            let side = max(Spacing.inner(W), W * 0.5 - 380 - list / 2)
            let top = Spacing.innerTop(H)
            area = NSRect(x: side, y: top, width: max(0, W - side * 2), height: max(0, H - top * 2))
        }
        for t in tabs where t.holder === self {
            guard let p = t.page else { continue }
            p.area = area
            p.list = list
            p.gap = gap
            p.small = small
            p.bare = full
            p.frame = bounds
            p.needsLayout = true
        }
    }

    override func layout() {
        super.layout()
        let W = bounds.width, H = bounds.height
        let small = W < 760 || H < 560
        layoutPages()
        fullButton.chosen = full
        for (b, c) in [(favo, Corner.topLeft), (novaButton, .topRight), (info, .bottomLeft), (fullButton, .bottomRight)] {
            let h = CGFloat(b.shown.count) * SideButton.advance + SideButton.size * 0.55
            b.top = true
            let isLeft = c == .topLeft || c == .bottomLeft
            b.frame = Spacing.button(width: SideButton.width, height: h, left: isLeft, top: c == .topLeft || c == .topRight, W, H)
            // FULL: none (Esc or ⇧⌘F bring them back)
            b.isHidden = small || full
        }
        // the tabs' dashes on the buttons' columns, between the buttons (as ReSurf's)
        let colTop = Spacing.innerTop(H) + 135
        left.frame = Spacing.side(NSRect(x: Spacing.column(W) - 29, y: colTop, width: 58, height: max(0, H - 2 * colTop)), W)
        right.frame = Spacing.side(NSRect(x: W - Spacing.column(W) - 29, y: colTop, width: 58, height: max(0, H - 2 * colTop)), W)
        left.isHidden = small || full
        right.isHidden = small || full
        strip.frame = NSRect(x: 0, y: 0, width: W, height: 28)
        marks.frame = NSRect(x: 14, y: 14, width: 13, height: 40)
        // the line between the commands and the conversation, over the page, while both are shown
        columnLine.mirrored = Arrange.sidesTraded
        if let p = page, p.list > 0, p.lineShown {
            columnLine.isHidden = false
            columnLine.place(x: p.lineX, top: p.area.minY, height: p.area.height)
            columnLine.frame = Spacing.side(columnLine.frame, W)
            addSubview(columnLine, positioned: .above, relativeTo: p)
        } else {
            columnLine.isHidden = true
        }
        popup?.frame = bounds
    }

    // ── keys ──

    func key(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .control, .option, .shift])
        if popup != nil {
            if [53, 36, 76].contains(e.keyCode) || (mods == [.command, .shift] && e.keyCode == 34) { closePopup() }
            return true
        }
        // a program with the terminal's keys (vim, python…): its own, but for ⌘ and its letters
        let programKeys = page?.programHasKeys ?? false
        // ⌃⇧← / ⌃⇧→: the line between the commands and the conversation moved
        if mods == [.control, .shift], e.keyCode == 123 || e.keyCode == 124, !columnLine.isHidden, !programKeys {
            columnLine.nudge(e.keyCode == 123 ? -1 : 1)
            return true
        }
        if mods == [.command, .shift] {
            switch e.keyCode {
            case 3: toggleFull(); return true                 // ⇧⌘F
            case 2: toggleFavorite(active); return true       // ⇧⌘D
            case 13: closeTab(active); return true            // ⇧⌘W
            case 34: openInfo(); return true                  // ⇧⌘I
            case 51: closeTab(active, remove: true); return true // ⇧⌘⌫: the tab gone, a favourite too
            case 126: moveTab(-1); return true
            case 125: moveTab(1); return true
            default: break
            }
        }
        if mods == .command {
            switch e.keyCode {
            case 45: (NSApp.delegate as? AppDelegate)?.newWindow(from: window); return true // ⌘N
            case 13: window?.close(); return true             // ⌘W: the window, its shells with it
            case 17, 40: newTab(); return true                // ⌘T, ⌘K
            case 4: toggleCommands(); return true             // ⌘H
            case 3: toggleFull(); return true                 // ⌘F
            default: break
            }
        }
        if e.keyCode == 48 && mods == .control { cycle(1); return true }              // ⌃Tab
        if e.keyCode == 48 && mods == [.control, .shift] { cycle(-1); return true }   // ⌃⇧Tab
        if mods == .shift && !programKeys {
            switch e.keyCode {
            case 126: cycle(-1); return true
            case 125: cycle(1); return true
            // ⇧← / ⇧→: the columns, while nothing is typed (else they choose letters)
            case 123 where page?.input?.string.isEmpty ?? true: toColumn(favorite: true); return true
            case 124 where page?.input?.string.isEmpty ?? true: toColumn(favorite: false); return true
            default: break
            }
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
