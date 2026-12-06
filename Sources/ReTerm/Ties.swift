import AppKit

/// ReTerm's Monolith: two windows joined become one page. Both in the same mode (two terminals, two chats):
/// the first (left, or on top) turns into the history, the other the conversation; one picked in the history
/// opens beside it. A terminal and a chat: the chat sees the terminal, its folder and its last commands with
/// what they answered going with each message, so it can be asked about what just happened there. Both without
/// their side buttons and choices. Apart again, each is a window of its own.
enum Ties {
    enum Role {
        /// the history alone, its picks opened beside
        case history
        /// the conversation alone, no history
        case talk
        /// a terminal and a chat side by side, each alone, the chat seeing the terminal
        case together
    }

    private static var all: [TermWindow] { NSApp.windows.compactMap { $0 as? TermWindow } }

    static func partner(of m: MainView?) -> MainView? { (Monolith.partner(of: m?.window) as? TermWindow)?.main }

    /// worked out as they are now: a window switched to the other mode changes it
    static func role(of m: MainView?) -> Role? {
        guard let m, let o = partner(of: m) else { return nil }
        if m.mode != o.mode { return .together }
        return Monolith.leads(m.window) ? .history : .talk
    }

    static func start() {
        NotificationCenter.default.addObserver(forName: Monolith.changed, object: nil, queue: .main) { _ in
            for w in all { w.main.joined = Monolith.joined(w) }
        }
    }

    /// a mode switched in one of the two: both laid out again
    static func switched(_ m: MainView) {
        m.needsLayout = true
        partner(of: m)?.needsLayout = true
    }

    /// one picked in the history: opened beside it (true), or here as ever (false)
    static func picked(_ page: ModePage, _ id: String) -> Bool {
        guard let m = page.main, role(of: m) == .history, let o = partner(of: m) else { return false }
        o.page?.open(id)
        return true
    }

    /// what the terminal beside the chat shows, to go with what is asked
    static func terminal(beside chat: ModePage) -> String? {
        guard let m = chat.main, role(of: m) == .together, m.mode == "chat", let o = partner(of: m) else { return nil }
        return o.term.context
    }
}
