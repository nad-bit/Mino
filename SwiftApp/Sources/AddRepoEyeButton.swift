import Cocoa

/// Keeps the eye still while letting its pupil follow the pointer across the popover.
@MainActor
final class AddRepoEyeButton: NSButton {
    private weak var trackedView: NSView?
    private weak var trackedWindow: NSWindow?
    private var tracking: NSTrackingArea?
    private var originalAcceptsMouseMovedEvents = false
    private var gazeTimer: Timer?
    private var pupilOffset = CGPoint.zero
    private var targetOffset = CGPoint.zero

    var eyeColor = Utils.appIconColor {
        didSet { needsDisplay = true }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        imagePosition = .imageOnly
        imageScaling = .scaleProportionallyDown
        setButtonType(.momentaryChange)
        let close = Translations.get("close")
        toolTip = close
        setAccessibilityLabel(close)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    func startFollowingPointer(in view: NSView) {
        stopFollowingPointer()
        guard let window = view.window else { return }
        trackedView = view
        trackedWindow = window
        originalAcceptsMouseMovedEvents = window.acceptsMouseMovedEvents
        window.acceptsMouseMovedEvents = true
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited, .mouseMoved],
                                  owner: self, userInfo: nil)
        view.addTrackingArea(area)
        tracking = area
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(motionPreferenceChanged(_:)),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
        motionPreferenceChanged()
    }

    func stopFollowingPointer() {
        if let tracking { trackedView?.removeTrackingArea(tracking) }
        tracking = nil
        trackedView = nil
        trackedWindow?.acceptsMouseMovedEvents = originalAcceptsMouseMovedEvents
        trackedWindow = nil
        NSWorkspace.shared.notificationCenter.removeObserver(
            self, name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
        centerPupil()
    }

    func blink(closing: Bool = false) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        if let layer, layer.anchorPoint != CGPoint(x: 0.5, y: 0.5) {
            let frame = layer.frame
            layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            layer.position = CGPoint(x: frame.midX, y: frame.midY)
        }
        let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
        blink.values = closing ? [1, 0.06] : [1, 0.06, 1]
        blink.duration = closing ? 0.20 : 0.26
        blink.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        if closing {
            stopFollowingPointer()
            blink.fillMode = .forwards
            blink.isRemovedOnCompletion = false
        }
        layer?.add(blink, forKey: "mino.addRepoBlink")
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }

    override func mouseMoved(with event: NSEvent) {
        updateGaze(at: event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        movePupil(toward: .zero)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stopFollowingPointer() }
        super.viewWillMove(toWindow: newWindow)
    }

    @objc private func motionPreferenceChanged(_ notification: Notification? = nil) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            centerPupil()
        } else if let window = trackedWindow {
            updateGaze(at: window.mouseLocationOutsideOfEventStream)
        }
    }

    private func updateGaze(at location: NSPoint) {
        guard let trackedView else { return }
        guard trackedView.bounds.contains(trackedView.convert(location, from: nil)) else {
            movePupil(toward: .zero)
            return
        }
        let point = convert(location, from: nil)
        movePupil(toward: FelineEyeIcon.pupilOffset(toward: point, in: bounds, flipped: isFlipped))
    }

    private func movePupil(toward offset: CGPoint) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            centerPupil()
            return
        }
        targetOffset = offset
        guard pupilOffset != targetOffset, gazeTimer == nil else { return }

        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else {
                    timer.invalidate()
                    return
                }
                self.advanceGaze()
            }
        }
        gazeTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func advanceGaze() {
        let dx = targetOffset.x - pupilOffset.x
        let dy = targetOffset.y - pupilOffset.y
        if hypot(dx, dy) < 0.02 {
            pupilOffset = targetOffset
            gazeTimer?.invalidate()
            gazeTimer = nil
        } else {
            pupilOffset.x += 0.26 * dx
            pupilOffset.y += 0.26 * dy
        }
        needsDisplay = true
    }

    private func centerPupil() {
        gazeTimer?.invalidate()
        gazeTimer = nil
        pupilOffset = .zero
        targetOffset = .zero
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        FelineEyeIcon.drawSolid(center: CGPoint(x: bounds.midX, y: bounds.midY),
                               scale: min(bounds.width / 20, bounds.height / 13),
                               flipped: isFlipped, color: eyeColor, pupilOffset: pupilOffset)
    }
}
