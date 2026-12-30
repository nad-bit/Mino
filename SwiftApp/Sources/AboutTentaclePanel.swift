import Cocoa

/// Decorative companion to the About popover.
@MainActor
final class AboutTentaclePanel: NSPanel {
    private struct Placement {
        let frame: NSRect
        let extendsLeft: Bool
    }

    private static let anchorNotifications = [NSWindow.didMoveNotification, NSWindow.didResizeNotification,
                                              NSWindow.didChangeScreenNotification]
    private let tentacles = [
        AboutTentacleView(width: 78, height: 82, duration: 9.5, delay: 0.55, curl: -5),
        AboutTentacleView(width: 96, height: 100, duration: 8, delay: 0, curl: 0),
        AboutTentacleView(width: 70, height: 77, duration: 10.5, delay: 1.15, curl: 6)
    ]
    private weak var anchorView: NSView?
    private var appearanceObserver: NSKeyValueObservation?
    private var greetingReset: DispatchWorkItem?
    private var refreshing = false

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.nonactivatingPanel, .borderless],
                   backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        let container = NSView()
        tentacles.forEach { container.addSubview($0) }
        contentView = container
    }

    func show(attachedTo view: NSView) {
        if anchorView === view {
            reposition()
            return
        }
        hide()
        guard let window = view.window else { return }
        anchorView = view

        // A separate panel preserves NSPopover's transient click-outside behavior.
        let center = NotificationCenter.default
        for name in Self.anchorNotifications {
            center.addObserver(self, selector: #selector(reposition(_:)), name: name, object: window)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(updateMotion(_:)),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
        appearanceObserver = window.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in
                self?.syncAppearance()
            }
        }
        syncAppearance()
        reposition()
    }

    func hide() {
        for name in Self.anchorNotifications {
            NotificationCenter.default.removeObserver(self, name: name, object: anchorView?.window)
        }
        NSWorkspace.shared.notificationCenter.removeObserver(
            self, name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
        appearanceObserver?.invalidate()
        appearanceObserver = nil
        anchorView = nil
        conceal()
    }

    @objc private func reposition(_ notification: Notification? = nil) {
        guard let anchorView, let window = anchorView.window, window.windowNumber > 0 else {
            conceal()
            return
        }
        let anchor = window.convertToScreen(anchorView.convert(anchorView.bounds, to: nil))
        let screen = window.screen ?? NSScreen.screens.first { $0.frame.intersects(anchor) }
        let placements = placements(around: anchor, within: screen?.visibleFrame)
        guard let first = placements.first else {
            conceal()
            return
        }

        let panelFrame = placements.dropFirst().reduce(first.frame) { $0.union($1.frame) }
        setFrame(panelFrame, display: false)
        for (tentacle, placement) in zip(tentacles, placements) {
            let localFrame = placement.frame.offsetBy(dx: -panelFrame.minX, dy: -panelFrame.minY)
            tentacle.place(in: localFrame, extendsLeft: placement.extendsLeft)
        }
        level = window.level
        order(.below, relativeTo: window.windowNumber)
        updateMotion()
    }

    private func placements(around anchor: NSRect, within visibleFrame: NSRect?) -> [Placement] {
        let overlap: CGFloat = 2
        let leftSpace = visibleFrame.map { anchor.minX + overlap - $0.minX } ?? .infinity
        let rightSpace = visibleFrame.map { $0.maxX - anchor.maxX + overlap } ?? .infinity
        let minimumWidth: CGFloat = 42
        guard max(leftSpace, rightSpace) >= minimumWidth, anchor.height > 0 else { return [] }

        // When the popover sits against a screen edge, stagger all three on the roomier side.
        let singleSide = min(leftSpace, rightSpace) < minimumWidth
        let leftSides = singleSide ? Array(repeating: leftSpace > rightSpace, count: tentacles.count) : [true, false, false]
        let verticalPositions: [CGFloat] = singleSide ? [0.02, 0.34, 0.66] : [0.07, 0.02, 0.45]
        let maximumHeight = anchor.height * (singleSide ? 0.30 : 0.38)

        return tentacles.indices.map { index in
            let extendsLeft = leftSides[index]
            let size = tentacles[index].designSize
            let width = min(size.width, extendsLeft ? leftSpace : rightSpace)
            let height = min(size.height, maximumHeight)
            let x = extendsLeft ? anchor.minX + overlap - width : anchor.maxX - overlap
            let y = anchor.minY + anchor.height * verticalPositions[index]
            return Placement(frame: NSRect(x: x, y: y, width: width, height: height), extendsLeft: extendsLeft)
        }
    }

    private func conceal() {
        greetingReset?.cancel()
        greetingReset = nil
        tentacles.forEach { $0.setMotionEnabled(false) }
        orderOut(nil)
    }

    func setRefreshing(_ refreshing: Bool) {
        guard self.refreshing != refreshing else { return }
        self.refreshing = refreshing
        if greetingReset == nil {
            tentacles.forEach { $0.setMotionEnabled(false) }
            updateMotion()
        }
    }

    func greet() {
        guard isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let duration: CFTimeInterval = 0.65
        let initialDelay: CFTimeInterval = 0.20
        let stagger: CFTimeInterval = 0.19
        let begin = CACurrentMediaTime() + initialDelay
        for (index, tentacle) in tentacles.enumerated() {
            tentacle.greet(beginTime: begin + Double(index) * stagger, duration: duration)
        }

        greetingReset?.cancel()
        let reset = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.greetingReset = nil
            self.tentacles.forEach { $0.setMotionEnabled(false) }
            self.updateMotion()
        }
        greetingReset = reset
        let finish = initialDelay + Double(tentacles.count - 1) * stagger + duration
        DispatchQueue.main.asyncAfter(deadline: .now() + finish + 0.05, execute: reset)
    }

    private func syncAppearance() {
        guard let window = anchorView?.window else { return }
        appearance = window.effectiveAppearance
    }

    @objc private func updateMotion(_ notification: Notification? = nil) {
        let enabled = isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        tentacles.forEach { $0.setMotionEnabled(enabled, refreshing: refreshing) }
    }
}

@MainActor
private final class AboutTentacleView: NSView {
    let designSize: NSSize
    private let duration: CFTimeInterval
    private let delay: CFTimeInterval
    private let curl: CGFloat
    private let material = NSVisualEffectView()
    private let maskLayer = CAShapeLayer()
    private let borderLayer = CAShapeLayer()
    private let animationKey = "tentacleSway"
    private var extendsLeft = false

    init(width: CGFloat, height: CGFloat, duration: CFTimeInterval, delay: CFTimeInterval, curl: CGFloat) {
        designSize = NSSize(width: width, height: height)
        self.duration = duration
        self.delay = delay
        self.curl = curl
        super.init(frame: NSRect(origin: .zero, size: designSize))
        wantsLayer = true

        material.material = .popover
        material.blendingMode = .behindWindow
        material.state = .active
        material.wantsLayer = true
        addSubview(material)
        material.layer?.mask = maskLayer

        borderLayer.fillColor = nil
        borderLayer.lineWidth = 0.5
        layer?.addSublayer(borderLayer)

        updateShape()
        updateBorderColor()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorderColor()
    }

    private func updateBorderColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            borderLayer.strokeColor = NSColor.separatorColor.withAlphaComponent(0.5).cgColor
        }
    }

    func place(in frame: NSRect, extendsLeft: Bool) {
        let shapeChanged = bounds.size != frame.size || self.extendsLeft != extendsLeft
        self.frame = frame
        guard shapeChanged else { return }
        setMotionEnabled(false)
        self.extendsLeft = extendsLeft
        updateShape()
    }

    private func updateShape() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        material.frame = bounds
        maskLayer.frame = bounds
        borderLayer.frame = bounds
        let rest = tentaclePath(tipOffset: 0)
        maskLayer.path = rest
        borderLayer.path = rest
        CATransaction.commit()
    }

    func setMotionEnabled(_ enabled: Bool, refreshing: Bool = false) {
        guard enabled else {
            maskLayer.removeAnimation(forKey: animationKey)
            borderLayer.removeAnimation(forKey: animationKey)
            return
        }
        guard maskLayer.animation(forKey: animationKey) == nil else { return }

        let offsets: [CGFloat] = refreshing ? [0, 9, -5, 5, 0, -6, 0] : [0, 6, -3, 3, 0, -4, 0]
        animatePath(offsets.map { tentaclePath(tipOffset: $0) },
                    keyTimes: [0, 0.16, 0.32, 0.47, 0.61, 0.81, 1],
                    beginTime: CACurrentMediaTime() + delay, duration: refreshing ? duration * 0.50 : duration, repeats: true)
    }

    func greet(beginTime: CFTimeInterval, duration: CFTimeInterval) {
        let startingPath = maskLayer.presentation()?.path ?? tentaclePath(tipOffset: 0)
        let offsets: [CGFloat] = [11, -7, 4, 0]
        let paths = [startingPath] + offsets.map { tentaclePath(tipOffset: $0) }
        animatePath(paths, keyTimes: [0, 0.26, 0.52, 0.75, 1],
                    beginTime: beginTime, duration: duration, repeats: false)
    }

    private func animatePath(_ paths: [CGPath], keyTimes: [NSNumber], beginTime: CFTimeInterval,
                             duration: CFTimeInterval, repeats: Bool) {
        let animation = CAKeyframeAnimation(keyPath: "path")
        animation.values = paths
        animation.keyTimes = keyTimes
        animation.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: paths.count - 1)
        animation.duration = duration
        animation.repeatCount = repeats ? .infinity : 0
        animation.beginTime = beginTime
        animation.fillMode = .backwards
        maskLayer.add(animation, forKey: animationKey)
        borderLayer.add(animation, forKey: animationKey)
    }

    private func tentaclePath(tipOffset: CGFloat) -> CGPath {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let scaledX = x * bounds.width / 96
            return CGPoint(x: extendsLeft ? bounds.width - scaledX : scaledX, y: y * bounds.height / 100)
        }

        let path = CGMutablePath()
        let tip = tipOffset + curl
        // Keep the broad lower arc of the ASA and taper toward the free end.
        path.move(to: point(0, 12))
        path.addCurve(to: point(42, 7), control1: point(14, 12), control2: point(21, 7))
        path.addCurve(to: point(86, 51), control1: point(71, 7), control2: point(86, 27))
        path.addCurve(to: point(70 + tip, 88), control1: point(86, 67), control2: point(80 + tip, 81))
        path.addCurve(to: point(64 + tip, 81), control1: point(65 + tip, 93), control2: point(58 + tip, 85))
        path.addCurve(to: point(69, 51), control1: point(70 + tip, 74), control2: point(69, 61))
        path.addCurve(to: point(42, 24), control1: point(69, 34), control2: point(59, 24))
        path.addCurve(to: point(0, 30), control1: point(23, 24), control2: point(15, 30))
        path.closeSubpath()
        return path
    }
}
