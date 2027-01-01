import AppKit

/// The line between a side list and what is shown (ReFile's folder and what the chosen one holds, ReNote's
/// notes and the note, ReTerm's commands and the conversation): 2 points, as bright as the side columns' dashes.
/// Dragged across, or ⌃⇧← / ⌃⇧→, it moves, the two sides kept as far from it each; a double click puts it back.
/// Where it stands is kept, a share of the window's width (from the list's side: the sides traded, from the right).
final class ColumnLine: NSView {
    /// how wide it is to take hold of
    static let reach: CGFloat = 14
    /// each ⌃⇧← / ⌃⇧→
    static let step: CGFloat = 0.02

    private let key: String
    /// where it stands before it is moved
    let plain: CGFloat
    /// the sides traded: the list on the right, the share counted from the right
    var mirrored = false
    /// moved: the window laid out anew
    var onMove: (() -> Void)?

    init(key: String, plain: CGFloat) {
        self.key = key
        self.plain = plain
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    var share: CGFloat {
        get {
            let v = UserDefaults.standard.double(forKey: key)
            return v > 0 ? CGFloat(v) : plain
        }
        set { UserDefaults.standard.set(Double(min(0.8, max(0.15, newValue))), forKey: key) }
    }

    /// where it stands across a window `W` wide, `least` clear of `from` and of `to`, as if the list were on the
    /// left (the sides traded, the window lays it out so and turns it round)
    func x(_ W: CGFloat, from a: CGFloat, to b: CGFloat, least: CGFloat) -> CGFloat {
        let at = W * share
        guard b - a > 2 * least else { return (a + b) / 2 }
        return min(max(at, a + least), b - least)
    }

    /// how much of the height between the two it is: a short line in its middle, as tall as a side column's dashes
    static let length: CGFloat = 0.175

    /// stood at `x`, in the middle of what runs from `top`, `height` tall
    func place(x: CGFloat, top: CGFloat, height: CGFloat) {
        let h = min(max(0, height), max(80, height * Self.length))
        frame = NSRect(x: x - Self.reach / 2, y: top + (height - h) / 2, width: Self.reach, height: h)
    }

    /// ⌃⇧← (-1) / ⌃⇧→ (+1): a step towards that side
    func nudge(_ way: CGFloat) {
        share += (mirrored ? -way : way) * Self.step
        onMove?()
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 1, alpha: 0.25).setFill()
        NSRect(x: (bounds.midX - 1).rounded(), y: 0, width: 2, height: bounds.height).fill()
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            UserDefaults.standard.removeObject(forKey: key)
            onMove?()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let s = superview, s.bounds.width > 0 else { return }
        let x = s.convert(event.locationInWindow, from: nil).x / s.bounds.width
        share = mirrored ? 1 - x : x
        onMove?()
    }
}
