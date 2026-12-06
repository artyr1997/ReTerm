import AppKit
import QuartzCore

// The hints (⌘I, while it is held): what each button and each piece is, for when one forgets. Over what they
// stand on, each one framed, a thin line drawn out of its frame — level, turned 45°, level again, as on the
// ReSpace page — to a small card of the apps' glass, a + at each corner as their windows have, with its name
// and a few words. The same in ReDesk and in every Re app (this file is the same in each); what is shown, and
// where, each one finds for itself.

/// what a button or a piece is: its name (as it is written) and what it does
struct Hint {
    var name: String
    var words: String
}

/// Drawn over the window (or the screen): the frames, the lines and the cards, coming in quickly one after another.
final class HintBoard: NSView {
    struct Target {
        /// where it is drawn, in the board's own points (from the bottom left)
        let rect: NSRect
        let hint: Hint
        /// how far the frame stands out of it: 0 for a side button, framed as when it is chosen
        var pad: CGFloat = 7
    }

    private enum Side { case left, right, top, bottom }

    private let targets: [Target]
    private let nameFont: NSFont
    private let wordsFont: NSFont
    /// a click anywhere on it
    var onClick: (() -> Void)?
    /// the app's sign, its kanji in ink, in the middle (in the apps' windows; none on the desk)
    var sign: NSImage?
    private var signLayer: CALayer?

    private static let ease = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1)
    private static let ink = NSColor(white: 1, alpha: 1)
    /// the + at a card's corners, as on the windows'
    static let arm: CGFloat = 7
    static let plusLine: CGFloat = 1.5
    static let pad = NSSize(width: 18, height: 14)
    /// how much darker a card's glass is: in the windows as their popups' (INFO's) pane, blurring the window
    /// under it; on the desk none, as a window's, blurring what is behind
    static var shade: CGFloat = 0.32

    init(frame: NSRect, targets: [Target], nameFont: NSFont, wordsFont: NSFont) {
        self.targets = targets
        self.nameFont = nameFont
        self.wordsFont = wordsFont
        super.init(frame: frame)
        wantsLayer = true
        layerUsesCoreImageFilters = true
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
        var card: NSRect       // the card's glass
        let text: NSAttributedString
        let textSize: NSSize
    }

    private func text(_ h: Hint) -> NSAttributedString {
        let s = NSMutableAttributedString(string: h.name.uppercased(), attributes: [
            .font: nameFont, .foregroundColor: Self.ink.withAlphaComponent(0.95), .kern: 3.2])
        guard !h.words.isEmpty else { return s }
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 3
        p.paragraphSpacingBefore = 8
        s.append(NSAttributedString(string: "\n" + h.words, attributes: [
            .font: wordsFont, .foregroundColor: Self.ink.withAlphaComponent(0.75), .paragraphStyle: p]))
        return s
    }

    /// a line 1 wide on the pixels' middle
    private static func crisp(_ v: CGFloat) -> CGFloat { v.rounded(.down) + 0.5 }

    private func layoutCards() -> [Placed] {
        let W = bounds.width, H = bounds.height
        let cardW = min(270, max(180, W * 0.2))
        let margin: CGFloat = 16
        var placed: [Placed] = targets.compactMap { t in
            guard t.rect.width > 1, t.rect.height > 1 else { return nil }
            let frame = t.rect.insetBy(dx: -t.pad, dy: -t.pad).integral
            let x = t.rect.midX / max(W, 1)
            let side: Side = x < 0.34 ? .left : x > 0.66 ? .right : (t.rect.midY > H / 2 ? .top : .bottom)
            let a = text(t.hint)
            let inner = a.boundingRect(with: NSSize(width: cardW - 2 * Self.pad.width, height: 1000), options: [.usesLineFragmentOrigin]).size
            let size = NSSize(width: ceil(inner.width), height: ceil(inner.height))
            let card = NSRect(x: 0, y: 0, width: cardW, height: size.height + 2 * Self.pad.height)
            return Placed(target: t, side: side, frame: frame, card: card, text: a, textSize: size)
        }

        // the left ones' cards in a column right of the furthest frame, the right ones' left of theirs; down the
        // column a little towards the middle of each (so the line turns), one under another
        let gapX = max(80, W * 0.07), gapY: CGFloat = 18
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
            var tops: [CGFloat] = []
            var below = H - margin
            for i in idx {
                let h = placed[i].card.height
                let lean = min(max((H / 2 - placed[i].frame.midY) * 0.3, -90), 90)
                let top = min(placed[i].frame.midY + lean + h / 2, below)
                tops.append(top)
                below = top - h - gapY
            }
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
                let y = side == .top ? f.minY - 56 - h : f.maxY + 56
                placed[i].card.origin = NSPoint(x: x, y: max(margin, min(y, H - margin - h)))
                right = x + cardW + 24
            }
        }
        for i in placed.indices { placed[i].card = placed[i].card.integral }
        return placed
    }

    /// out of the frame level, turned 45° about the middle, level again into the card (for the top and foot
    /// ones the same, upright); straight when they are near level
    private func leader(_ p: Placed) -> CGPath {
        let f = p.frame, c = p.card
        let path = CGMutablePath()
        let k = Self.crisp
        switch p.side {
        case .left, .right:
            let x1 = p.side == .left ? f.maxX : f.minX
            let x2 = p.side == .left ? c.minX : c.maxX
            var y1 = k(f.midY)
            let y2 = k(min(max(y1, c.minY + 16), c.maxY - 16))
            if abs(y2 - y1) < 14 { y1 = y2 }
            let sx: CGFloat = x2 >= x1 ? 1 : -1, sy: CGFloat = y2 >= y1 ? 1 : -1
            let dx = abs(x2 - x1), dy = abs(y2 - y1)
            let d = min(dx, dy), a = (x1 + sx * (dx - d) / 2).rounded()
            path.move(to: CGPoint(x: x1, y: y1))
            path.addLine(to: CGPoint(x: a, y: y1))
            path.addLine(to: CGPoint(x: a + sx * d, y: y1 + sy * d))
            path.addLine(to: CGPoint(x: a + sx * d, y: y2))
            path.addLine(to: CGPoint(x: x2, y: y2))
        case .top, .bottom:
            let y1 = p.side == .top ? f.minY : f.maxY
            let y2 = p.side == .top ? c.maxY : c.minY
            let x1 = k(f.midX)
            var x2 = k(min(max(x1, c.minX + 16), c.maxX - 16))
            if abs(x2 - x1) < 14 { x2 = x1 }
            let sx: CGFloat = x2 >= x1 ? 1 : -1, sy: CGFloat = y2 >= y1 ? 1 : -1
            let dx = abs(x2 - x1), dy = abs(y2 - y1)
            let d = min(dx, dy), a = (y1 + sy * (dy - d) / 2).rounded()
            path.move(to: CGPoint(x: x1, y: y1))
            path.addLine(to: CGPoint(x: x1, y: a))
            path.addLine(to: CGPoint(x: x1 + sx * d, y: a + sy * d))
            path.addLine(to: CGPoint(x: x2, y: a + sy * d))
            path.addLine(to: CGPoint(x: x2, y: y2))
        }
        return path
    }

    // ── shown ──

    private var lines: [CALayer] = []
    private var cards: [HintCard] = []
    private var gone = false

    /// the frames drawn round, the lines out of them, the cards in after them: quickly, one after another
    func show() {
        guard let root = layer else { return }
        let placed = layoutCards()
        let order: [Side: Int] = [.left: 0, .top: 1, .right: 2, .bottom: 3]
        let sorted = placed.sorted {
            if $0.side != $1.side { return order[$0.side]! < order[$1.side]! }
            return $0.side == .top || $0.side == .bottom ? $0.frame.midX < $1.frame.midX : $0.frame.midY > $1.frame.midY
        }
        let now = CACurrentMediaTime()
        if let sign { showSign(sign, root: root, at: now) }
        for (i, p) in sorted.enumerated() {
            let lag = 0.02 + Double(i) * 0.025

            let box = CAShapeLayer()
            let r = NSRect(x: p.frame.minX + 0.5, y: p.frame.minY + 0.5, width: p.frame.width - 1, height: p.frame.height - 1)
            let boxPath = CGMutablePath()
            boxPath.move(to: CGPoint(x: r.minX, y: r.maxY))
            boxPath.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            boxPath.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            boxPath.addLine(to: CGPoint(x: r.minX, y: r.minY))
            boxPath.closeSubpath()
            box.path = boxPath
            stroke(box, alpha: 0.55)
            root.addSublayer(box)
            draw(box, at: now + lag, duration: 0.2)

            let line = CAShapeLayer()
            line.path = leader(p)
            stroke(line, alpha: 0.45)
            root.addSublayer(line)
            draw(line, at: now + lag + 0.1, duration: 0.22)
            lines += [box, line]

            let card = HintCard(frame: p.card.insetBy(dx: -Self.arm, dy: -Self.arm), text: p.text, textSize: p.textSize)
            card.alphaValue = 0
            addSubview(card)
            cards.append(card)
            let home = card.frame
            let drift: CGFloat = 6
            switch p.side {
            case .left: card.frame = home.offsetBy(dx: -drift, dy: 0)
            case .right: card.frame = home.offsetBy(dx: drift, dy: 0)
            case .top: card.frame = home.offsetBy(dx: 0, dy: drift)
            case .bottom: card.frame = home.offsetBy(dx: 0, dy: -drift)
            }
            card.home = home
            DispatchQueue.main.asyncAfter(deadline: .now() + lag + 0.22) { [weak self, weak card] in
                guard let self, let card, !self.gone else { return }
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.2
                    ctx.timingFunction = Self.ease
                    card.animator().alphaValue = 1
                    card.animator().frame = home
                }
            }
        }
    }

    /// the sign soaking in, as ink into paper: out of a blur, a little larger, to itself
    private func showSign(_ image: NSImage, root: CALayer, at now: CFTimeInterval) {
        let side = min(max(min(bounds.width, bounds.height) * 0.2, 80), 200)
        let l = CALayer()
        l.frame = CGRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2, width: side, height: side).integral
        l.contents = image
        l.contentsGravity = .resizeAspect
        l.contentsScale = window?.backingScaleFactor ?? 2
        l.opacity = 0.9
        let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: 0])!
        blur.name = "blur"
        l.filters = [blur]
        root.addSublayer(l)
        signLayer = l
        let ease = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 0.9
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 1.12
        grow.toValue = 1
        let soak = CABasicAnimation(keyPath: "filters.blur.inputRadius")
        soak.fromValue = 18
        soak.toValue = 0
        let all = CAAnimationGroup()
        all.animations = [fade, grow, soak]
        all.beginTime = now + 0.04
        all.duration = 0.5
        all.timingFunction = ease
        all.fillMode = .backwards
        l.add(all, forKey: "in")
    }

    /// everything fading away together, at once
    func hide(_ done: @escaping () -> Void) {
        gone = true
        CATransaction.begin()
        for l in lines + (signLayer.map { [$0] } ?? []) {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = l.presentation()?.opacity ?? l.opacity
            fade.toValue = 0
            fade.duration = 0.12
            l.opacity = 0
            l.add(fade, forKey: "out")
        }
        CATransaction.commit()
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            for c in cards { c.animator().alphaValue = 0 }
        }, completionHandler: done)
    }

    /// --render-popups: as it is once everything has come in
    func picture() -> NSBitmapImageRep? {
        guard let root = layer else { return nil }
        func settle(_ l: CALayer) { l.removeAllAnimations(); l.sublayers?.forEach(settle) }
        gone = true
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale), pixelsHigh: Int(bounds.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else { return nil }
        ctx.setFillColor(NSColor(white: 0.16, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: bounds.width * scale, height: bounds.height * scale))
        ctx.scaleBy(x: scale, y: scale)
        for l in lines { settle(l); l.render(in: ctx) }
        // the cards (their glass is the system's: drawn here as a plain dark)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        for c in cards {
            let f = c.home
            ctx.saveGState()
            ctx.translateBy(x: f.minX, y: f.minY)
            NSColor(white: 0.12, alpha: 0.9).setFill()
            NSRect(x: Self.arm, y: Self.arm, width: f.width - 2 * Self.arm, height: f.height - 2 * Self.arm).fill()
            c.drawInk(in: NSRect(origin: .zero, size: f.size))
            ctx.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private func stroke(_ l: CAShapeLayer, alpha: CGFloat) {
        l.fillColor = nil
        l.strokeColor = Self.ink.withAlphaComponent(alpha).cgColor
        l.lineWidth = 1
        l.lineJoin = .miter
        l.lineCap = .square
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
}

/// A card: the apps' glass (the system's blur, as their windows), a + at each of its corners as theirs have, its
/// name and its words. Its frame is the glass and the +' arms reaching out past it.
final class HintCard: NSView {
    private let text: NSAttributedString
    private let textSize: NSSize
    private let glass = NSVisualEffectView()
    /// where it settles
    var home: NSRect = .zero

    init(frame: NSRect, text: NSAttributedString, textSize: NSSize) {
        self.text = text
        self.textSize = textSize
        super.init(frame: frame)
        wantsLayer = true
        glass.material = .hudWindow
        glass.blendingMode = HintBoard.shade > 0 ? .withinWindow : .behindWindow
        glass.state = .active
        glass.appearance = NSAppearance(named: .darkAqua)
        glass.frame = bounds.insetBy(dx: HintBoard.arm, dy: HintBoard.arm)
        glass.autoresizingMask = [.width, .height]
        addSubview(glass)
        // darker than the window under it
        let shade = NSView(frame: glass.frame)
        shade.wantsLayer = true
        shade.layer?.backgroundColor = NSColor(white: 0, alpha: HintBoard.shade).cgColor
        shade.autoresizingMask = [.width, .height]
        addSubview(shade)
        let ink = HintInk(frame: bounds)
        ink.card = self
        ink.autoresizingMask = [.width, .height]
        addSubview(ink)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// the + and the words, over the glass
    func drawInk(in b: NSRect) {
        let a = HintBoard.arm
        let paper = b.insetBy(dx: a, dy: a)
        let path = NSBezierPath()
        for p in [NSPoint(x: paper.minX, y: paper.minY), NSPoint(x: paper.maxX, y: paper.minY),
                  NSPoint(x: paper.minX, y: paper.maxY), NSPoint(x: paper.maxX, y: paper.maxY)] {
            let x = p.x.rounded() + 0.25, y = p.y.rounded() - 0.25
            path.move(to: NSPoint(x: x - a, y: y)); path.line(to: NSPoint(x: x + a, y: y))
            path.move(to: NSPoint(x: x, y: y - a)); path.line(to: NSPoint(x: x, y: y + a))
        }
        path.lineWidth = HintBoard.plusLine
        NSColor(white: 1, alpha: 0.5).setStroke()
        path.stroke()
        let pad = HintBoard.pad
        text.draw(with: NSRect(x: paper.minX + pad.width, y: paper.minY + pad.height, width: paper.width - 2 * pad.width, height: textSize.height),
                  options: [.usesLineFragmentOrigin])
    }
}

private final class HintInk: NSView {
    weak var card: HintCard?
    override func draw(_ dirtyRect: NSRect) { card?.drawInk(in: bounds) }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
