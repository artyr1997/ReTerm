import AppKit

/// Monolith (ReDesk's ⌃⌥-): two of this app's windows side by side made one. ReDesk says which
/// (com.artursavytskyi.re.corners: the other's place, whether this one leads, left of it or over it); each
/// window's partner is kept here, and the app told (`changed`) once both have heard, to tie the two together
/// (each app its own way: Ties) and lay them out without their side buttons.
enum Monolith {
    static let changed = Notification.Name("ReMonolithChanged")

    private final class Link {
        weak var other: NSWindow?
        let lead: Bool
        let across: Bool
        init(_ other: NSWindow, lead: Bool, across: Bool) {
            self.other = other
            self.lead = lead
            self.across = across
        }
    }

    private static var links: [ObjectIdentifier: Link] = [:]
    private static var pending = false

    /// the window joined to `w`, if both say so and both are shown
    static func partner(of w: NSWindow?) -> NSWindow? {
        guard let w, w.isVisible, let o = links[ObjectIdentifier(w)]?.other, o.isVisible,
              links[ObjectIdentifier(o)]?.other === w else { return nil }
        return o
    }

    static func joined(_ w: NSWindow?) -> Bool { partner(of: w) != nil }

    /// whether `w` is the first of the two (on the left, or on top)
    static func leads(_ w: NSWindow?) -> Bool {
        guard let w, joined(w) else { return false }
        return links[ObjectIdentifier(w)]?.lead ?? false
    }

    /// whether the two stand side by side (else one over the other)
    static func across(_ w: NSWindow?) -> Bool {
        guard let w else { return true }
        return links[ObjectIdentifier(w)]?.across ?? true
    }

    /// ReDesk's word about `w`: the window joined to it (found by its place among `windows`), or none
    static func told(_ w: NSWindow, _ info: [AnyHashable: Any], among windows: [NSWindow]) {
        func number(_ key: String) -> Double { (info[key] as? NSNumber)?.doubleValue ?? -1 }
        var other: NSWindow?
        if number("pw") > 0 {
            let top = NSScreen.screens.first?.frame.maxY ?? 0
            let near = { (a: Double, b: Double) in abs(a - b) < 24 }
            other = windows.first {
                $0 !== w && near($0.frame.minX, number("px")) && near(top - $0.frame.maxY, number("py"))
                    && near($0.frame.width, number("pw")) && near($0.frame.height, number("ph"))
            }
        }
        let id = ObjectIdentifier(w)
        let lead = number("lead") == 1, across = (info["way"] as? String) != "down"
        if let l = links[id], l.other === other, l.lead == lead, l.across == across { return }
        if let other { links[id] = Link(other, lead: lead, across: across) } else { links[id] = nil }
        // the other's word comes a moment later: told once both have heard
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            pending = false
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    /// a window closed: whatever it was joined to, alone again
    static func forget(_ w: NSWindow) {
        guard links.removeValue(forKey: ObjectIdentifier(w)) != nil else { return }
        DispatchQueue.main.async { NotificationCenter.default.post(name: changed, object: nil) }
    }
}
