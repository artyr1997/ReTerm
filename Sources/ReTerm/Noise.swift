import AppKit

/// Grain on the windows' glass, as on the landing's film: fine light and dark dots, faint. On or off in ReDesk
/// (Settings › Noise), the same in every Re app: kept in ReDesk's own settings ("noise", on unless turned off),
/// told by com.artursavytskyi.re.noise ("on" / "off").
enum Noise {
    static let changed = Notification.Name("ReSpace.noise")

    private(set) static var on: Bool = UserDefaults(suiteName: "com.artursavytskyi.redesk")?.object(forKey: "noise") as? Bool ?? true

    private static var listening = false

    static func listen() {
        guard !listening else { return }
        listening = true
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.artursavytskyi.re.noise"), object: nil, queue: .main) { note in
            on = (note.object as? String) != "off"
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    /// a tile of 256 × 256 points (twice the dots on a Retina screen): each dot white or black, seen by how far
    /// its grey is from the middle, at most `strength`; laid side by side it shows no seam
    static let tile: NSImage = {
        let side = 512
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        var seed: UInt64 = 0x5245_5350_4143_45
        for i in 0..<(side * side) {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let v = Double((seed >> 33) & 0xFFFF) / 65535  // 0…1
            let light = v > 0.5
            let a = UInt8(min(255, abs(v - 0.5) * 2 * strength * 255))
            // premultiplied: white at a is (a, a, a, a), black is (0, 0, 0, a)
            let c: UInt8 = light ? a : 0
            bytes[i * 4] = c; bytes[i * 4 + 1] = c; bytes[i * 4 + 2] = c; bytes[i * 4 + 3] = a
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return NSImage(cgImage: image, size: NSSize(width: side / 2, height: side / 2))
    }()

    static let strength: Double = 0.14
}

/// The grain over a glass: the tile repeated, clicks going through; shown while Noise is on.
final class NoiseView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor(patternImage: Noise.tile).cgColor
        autoresizingMask = [.width, .height]
        isHidden = !Noise.on
        Noise.listen()
        NotificationCenter.default.addObserver(forName: Noise.changed, object: nil, queue: .main) { [weak self] _ in
            self?.isHidden = !Noise.on
        }
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
