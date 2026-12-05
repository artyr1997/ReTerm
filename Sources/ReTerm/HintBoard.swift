import AppKit
import QuartzCore

// The hints (⌘I): what each button and each piece is, for when one forgets. Over what they stand on, each one
// framed, a thin line drawn out of its frame — level, turned 45°, level again, as on the ReSpace page — to a
// small see-through card with its name and a few words. The same in ReDesk and in every Re app (this file is
// the same in each); what is shown, and where, each one finds for itself.

/// what a button or a piece is: its name (as it is written) and what it does
struct Hint {
    var name: String
    var words: String
}

/// Drawn over the window (or the screen): the frames, the lines and the cards, coming in one after another.
final class HintBoard: NSView {
    struct Target {
        /// where it stands, in the board's own points (from the bottom left)
        let rect: NSRect
        let hint: Hint
    }

    private enum Side { case left, right, top, bottom }

    private let targets: [Target]
    private let nameFont: NSFont
    private let wordsFont: NSFont
    /// a click anywhere on it
    var onClick: (() -> Void)?

    private static let ease = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1)
    private static let ink = NSColor(white: 1, alpha: 1)

    init(frame: NSRect, targets: [Target], nameFont: NSFont, wordsFont: NSFont) {
        self.targets = targets
        self.nameFont = nameFont
        self.wordsFont = wordsFont
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func rightMouseDown(with event: NSEvent) { onClick?() }
    override func scrollWheel(with event: NSEvent) {}
    override func resetCursorRects() { addCursorRect(bounds, cursor: .arrow) }

    // ── laid out ──

    private struct Placed {
        let target: Target
        let side: Side
        let frame: NSRect      // the frame round the target
        var card: NSRect       // the card
        let text: NSAttributedString
        let textSize: NSSize
    }

    private static let pad = NSSize(width: 18, height: 14)

    private func text(_ h: Hint) -> NSAttributedString {
        let s = NSMutableAttributedString(string: h.name.uppercased(), attributes: [
            .font: nameFont, .foregroundColor: Self.ink.withAlphaComponent(0.95), .kern: 3.2])
        guard !h.words.isEmpty else { return s }
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 3
        p.paragraphSpacingBefore = 8
        s.append(NSAttributedString(string: "\n" + h.words, attributes: [
            .font: wordsFont, .foregroundColor: Self.ink.withAlphaComponent(0.72), .paragraphStyle: p]))
        return s
    }

    private func layoutCards() -> [Placed] {
        let W = bounds.width, H = bounds.height
        let cardW = min(270, max(180, W * 0.2))
        let margin: CGFloat = 16
        var placed: [Placed] = targets.compactMap { t in
            guard t.rect.width > 1, t.rect.height > 1 else { return nil }
            let frame = t.rect.insetBy(dx: -10, dy: -10).integral
            let x = t.rect.midX / max(W, 1)
            let side: Side = x < 0.34 ? .left : x > 0.66 ? .right : (t.rect.midY > H / 2 ? .top : .bottom)
            let a = text(t.hint)
            let inner = a.boundingRect(with: NSSize(width: cardW - 2 * Self.pad.width, height: 1000), options: [.usesLineFragmentOrigin]).size
            let size = NSSize(width: ceil(inner.width), height: ceil(inner.height))
            let card = NSRect(x: 0, y: 0, width: cardW, height: size.height + 2 * Self.pad.height)
            return Placed(target: t, side: side, frame: frame, card: card, text: a, textSize: size)
        }

        // the left ones' cards in a column right of the furthest frame, the right ones' left of theirs; down the
        // column as near level with each as they fit, one under another
        let gapX = max(80, W * 0.07), gapY: CGFloat = 14
        for side in [Side.left, .right] {
            let idx = placed.indices.filter { placed[$0].side == side }.sorted { placed[$0].frame.midY > placed[$1].frame.midY }
            guard !idx.isEmpty else { continue }
            var x: CGFloat
            if side == .left {
                x = (idx.map { placed[$0].frame.maxX }.max() ?? 0) + gapX
                x = min(x, W - cardW - margin)
            } else {
                x = (idx.map { placed[$0].frame.minX }.min() ?? W) - gapX - cardW
                x = max(x, margin)
            }
            // top down, each as high as its target or under the one before
            var tops: [CGFloat] = []
            var below = H - margin
            for i in idx {
                let h = placed[i].card.height
                // a little towards the middle, so the line turns on its way
                let lean = min(max((H / 2 - placed[i].frame.midY) * 0.3, -90), 90)
                let top = min(placed[i].frame.midY + lean + h / 2, below)
                tops.append(top)
                below = top - h - gapY
            }
            // past the foot: the whole column up as far as it must
            if let last = idx.last, let lastTop = tops.last {
                let foot = lastTop - placed[last].card.height
                if foot < margin { tops = tops.map { min($0 + (margin - foot), H - margin) } }
            }
            for (k, i) in idx.enumerated() {
                placed[i].card.origin = NSPoint(x: x, y: tops[k] - placed[i].card.height)
            }
        }
        // the top ones' cards under them, the foot ones' above, side by side as they fit
        for side in [Side.top, .bottom] {
            let idx = placed.indices.filter { placed[$0].side == side }.sorted { placed[$0].frame.midX < placed[$1].frame.midX }
            var right = margin
            for i in idx {
                let f = placed[i].frame
                var x = max(f.midX - cardW / 2, right)
                x = min(x, W - cardW - margin)
                let h = placed[i].card.height
                let y = side == .top ? f.minY - 72 - h : f.maxY + 72
                placed[i].card.origin = NSPoint(x: x, y: max(margin, min(y, H - margin - h)))
                right = x + cardW + 24
            }
        }
        return placed
    }

    /// out of the frame level, turned 45° about the middle, level again into the card (for the top and foot
    /// ones the same, upright)
    private func leader(_ p: Placed) -> CGPath {
        let f = p.frame, c = p.card
        let path = CGMutablePath()
        switch p.side {
        case .left, .right:
            let x1 = p.side == .left ? f.maxX : f.minX
            let y1 = f.midY
            let x2 = p.side == .left ? c.minX : c.maxX
            let y2 = min(max(y1, c.minY + 16), c.maxY - 16)
            let sx: CGFloat = x2 >= x1 ? 1 : -1, sy: CGFloat = y2 >= y1 ? 1 : -1
            let dx = abs(x2 - x1), dy = abs(y2 - y1)
            let d = min(dx, dy), flat = (dx - d) / 2
            let a = x1 + sx * flat
            path.move(to: CGPoint(x: x1, y: y1))
            path.addLine(to: CGPoint(x: a, y: y1))
            path.addLine(to: CGPoint(x: a + sx * d, y: y1 + sy * d))
            path.addLine(to: CGPoint(x: a + sx * d, y: y2))
            path.addLine(to: CGPoint(x: x2, y: y2))
        case .top, .bottom:
            let y1 = p.side == .top ? f.minY : f.maxY
            let x1 = f.midX
            let y2 = p.side == .top ? c.maxY : c.minY
            let x2 = min(max(x1, c.minX + 16), c.maxX - 16)
            let sx: CGFloat = x2 >= x1 ? 1 : -1, sy: CGFloat = y2 >= y1 ? 1 : -1
            let dx = abs(x2 - x1), dy = abs(y2 - y1)
            let d = min(dx, dy), flat = (dy - d) / 2
            let a = y1 + sy * flat
            path.move(to: CGPoint(x: x1, y: y1))
            path.addLine(to: CGPoint(x: x1, y: a))
            path.addLine(to: CGPoint(x: x1 + sx * d, y: a + sy * d))
            path.addLine(to: CGPoint(x: x2, y: a + sy * d))
            path.addLine(to: CGPoint(x: x2, y: y2))
        }
        return path
    }

    // ── shown ──

    private var shown: [CALayer] = []

    /// the frames drawn round, the lines out of them, the cards in after them: one thing after another
    func show() {
        guard let root = layer else { return }
        let scale = window?.backingScaleFactor ?? 2
        let placed = layoutCards()
        // in reading order: the left column, the top, the right, the foot
        let order: [Side: Int] = [.left: 0, .top: 1, .right: 2, .bottom: 3]
        let sorted = placed.sorted {
            if $0.side != $1.side { return order[$0.side]! < order[$1.side]! }
            return $0.side == .top || $0.side == .bottom ? $0.frame.midX < $1.frame.midX : $0.frame.midY > $1.frame.midY
        }
        let now = CACurrentMediaTime()
        for (i, p) in sorted.enumerated() {
            let start = now + 0.12 + Double(i) * 0.07

            let box = CAShapeLayer()
            let r = p.frame.insetBy(dx: 0.5, dy: 0.5)
            let boxPath = CGMutablePath()
            boxPath.move(to: CGPoint(x: r.minX, y: r.maxY))
            boxPath.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            boxPath.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            boxPath.addLine(to: CGPoint(x: r.minX, y: r.minY))
            boxPath.closeSubpath()
            box.path = boxPath
            stroke(box, alpha: 0.5)
            root.addSublayer(box)
            draw(box, at: start, duration: 0.55)

            let line = CAShapeLayer()
            line.path = leader(p)
            stroke(line, alpha: 0.42)
            root.addSublayer(line)
            draw(line, at: start + 0.3, duration: 0.6)

            let card = cardLayer(p, scale: scale)
            root.addSublayer(card)
            arrive(card, from: p.side, at: start + 0.62)

            shown += [box, line, card]
        }
    }

    /// --render-popups: as it is once everything has come in
    func picture() -> NSBitmapImageRep? {
        guard let root = layer else { return nil }
        func settle(_ l: CALayer) { l.removeAllAnimations(); l.sublayers?.forEach(settle) }
        settle(root)
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale), pixelsHigh: Int(bounds.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else { return nil }
        ctx.setFillColor(NSColor(white: 0.16, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: bounds.width * scale, height: bounds.height * scale))
        ctx.scaleBy(x: scale, y: scale)
        root.render(in: ctx)
        return rep
    }

    /// everything fading away together, quickly
    func hide(_ done: @escaping () -> Void) {
        CATransaction.begin()
        CATransaction.setCompletionBlock(done)
        for l in shown {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = l.presentation()?.opacity ?? l.opacity
            fade.toValue = 0
            fade.duration = 0.22
            fade.timingFunction = CAMediaTimingFunction(name: .easeIn)
            l.opacity = 0
            l.add(fade, forKey: "out")
        }
        CATransaction.commit()
    }

    private func stroke(_ l: CAShapeLayer, alpha: CGFloat) {
        l.fillColor = nil
        l.strokeColor = Self.ink.withAlphaComponent(alpha).cgColor
        l.lineWidth = 1.5
        l.lineJoin = .miter
        l.lineCap = .butt
        l.strokeEnd = 0
    }

    /// drawn along, from nothing to the whole of it
    private func draw(_ l: CAShapeLayer, at: CFTimeInterval, duration: Double) {
        let a = CABasicAnimation(keyPath: "strokeEnd")
        a.fromValue = 0
        a.toValue = 1
        a.beginTime = at
        a.duration = duration
        a.timingFunction = Self.ease
        a.fillMode = .backwards
        l.strokeEnd = 1
        l.add(a, forKey: "draw")
    }

    /// the card: faint glass, a thin + at each corner as the windows have, its name and its words
    private func cardLayer(_ p: Placed, scale: CGFloat) -> CALayer {
        let c = p.card.integral
        let l = CALayer()
        l.frame = c
        l.contentsScale = scale
        let image = NSImage(size: c.size, flipped: false) { [self] rect in
            NSColor(white: 0, alpha: 0.42).setFill()
            rect.fill()
            let arm: CGFloat = 6
            let marks = NSBezierPath()
            for q in [NSPoint(x: 0.5, y: 0.5), NSPoint(x: rect.maxX - 0.5, y: 0.5), NSPoint(x: 0.5, y: rect.maxY - 0.5),
                      NSPoint(x: rect.maxX - 0.5, y: rect.maxY - 0.5)] {
                let sx: CGFloat = q.x < rect.midX ? 1 : -1, sy: CGFloat = q.y < rect.midY ? 1 : -1
                marks.move(to: NSPoint(x: q.x, y: q.y)); marks.line(to: NSPoint(x: q.x + sx * arm, y: q.y))
                marks.move(to: NSPoint(x: q.x, y: q.y)); marks.line(to: NSPoint(x: q.x, y: q.y + sy * arm))
            }
            marks.lineWidth = 1
            Self.ink.withAlphaComponent(0.6).setStroke()
            marks.stroke()
            p.text.draw(with: NSRect(x: Self.pad.width, y: Self.pad.height, width: rect.width - 2 * Self.pad.width, height: p.textSize.height),
                        options: [.usesLineFragmentOrigin])
            _ = self
            return true
        }
        l.contents = image.layerContents(forContentsScale: scale)
        return l
    }

    /// in from a few points short of its place, settling as it shows
    private func arrive(_ l: CALayer, from side: Side, at: CFTimeInterval) {
        let drift: CGFloat = 10
        let v: CGPoint
        switch side {
        case .left: v = CGPoint(x: -drift, y: 0)
        case .right: v = CGPoint(x: drift, y: 0)
        case .top: v = CGPoint(x: 0, y: drift)
        case .bottom: v = CGPoint(x: 0, y: -drift)
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = CGPoint(x: l.position.x + v.x, y: l.position.y + v.y)
        move.toValue = l.position
        let group = CAAnimationGroup()
        group.animations = [fade, move]
        group.beginTime = at
        group.duration = 0.5
        group.timingFunction = Self.ease
        group.fillMode = .backwards
        l.add(group, forKey: "in")
    }
}
