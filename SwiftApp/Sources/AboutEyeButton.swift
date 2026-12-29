import Cocoa

/// The About icon can briefly blink and look toward the pointer.
@MainActor
final class AboutEyeButton: NSButton {
    private enum Reaction {
        case watching(since: CFTimeInterval)
        case flash
    }

    private static let blinkDuration: CFTimeInterval = 0.30
    private static let reactionDuration: CFTimeInterval = 2.45
    private let background = NSGradient(
        starting: NSColor(srgbRed: 0.15, green: 0.15, blue: 0.18, alpha: 1),
        ending: NSColor(srgbRed: 0.05, green: 0.05, blue: 0.08, alpha: 1)
    )
    private var reaction: Reaction?
    private var reactionTimer: Timer?
    var onGreeting: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        title = ""
        setButtonType(.momentaryChange)
        setAccessibilityLabel("Mino")
        target = self
        action = #selector(activateEye)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    @objc private func activateEye() {
        playReaction(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func playReaction(reduceMotion: Bool) {
        stopReaction()
        reaction = reduceMotion ? .flash : .watching(since: CACurrentMediaTime())
        let timer = Timer(timeInterval: reduceMotion ? 0.45 : 1.0 / 60, repeats: !reduceMotion) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.advanceReaction()
            }
        }
        reactionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        if !reduceMotion { onGreeting?() }
        needsDisplay = true
    }

    func stopReaction() {
        reactionTimer?.invalidate()
        reactionTimer = nil
        reaction = nil
        needsDisplay = true
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stopReaction() }
        super.viewWillMove(toWindow: newWindow)
    }

    private func advanceReaction() {
        guard case let .watching(start) = reaction,
              CACurrentMediaTime() - start < Self.reactionDuration,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            stopReaction()
            return
        }
        needsDisplay = true
    }

    private func eyePose() -> (openness: CGFloat, pupilOffset: CGPoint) {
        guard case let .watching(start) = reaction else { return (1, .zero) }
        let elapsed = CACurrentMediaTime() - start
        if elapsed < Self.blinkDuration {
            let blink = sin(.pi * elapsed / Self.blinkDuration)
            return (1 - 0.94 * blink * blink, .zero)
        }
        guard let window else { return (1, .zero) }
        let pointer = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let target = FelineEyeIcon.pupilOffset(toward: pointer, in: bounds, flipped: isFlipped)
        let follow = min(1, max(0, (elapsed - Self.blinkDuration) / 0.20),
                         max(0, (Self.reactionDuration - elapsed) / 0.35))
        return (1, CGPoint(x: target.x * follow, y: target.y * follow))
    }

    override func draw(_ dirtyRect: NSRect) {
        // The bundled app icon leaves a margin around the squircle.
        let side = min(bounds.width, bounds.height) * 0.82
        guard side > 0 else { return }
        let tile = NSRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        let radius = side * 224 / 1024
        let backgroundPath = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)
        background?.draw(in: backgroundPath, angle: isFlipped ? 90 : -90)
        NSColor.white.withAlphaComponent(0.10).setStroke()
        backgroundPath.lineWidth = 0.75
        backgroundPath.stroke()

        let pose = eyePose()
        let tint = AppPersonality.color
        let color: NSColor
        if case .flash = reaction {
            color = tint.blended(withFraction: 0.5, of: .white) ?? tint
        } else {
            color = tint
        }
        FelineEyeIcon.drawSolid(center: CGPoint(x: tile.midX, y: tile.midY), scale: side * 36 / 1024,
                               flipped: isFlipped, color: color,
                               pupilOffset: pose.pupilOffset, openness: pose.openness)
    }
}
