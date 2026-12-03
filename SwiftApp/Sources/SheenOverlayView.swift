import Cocoa
import QuartzCore

/// An unobtrusive, hit-test transparent overlay that sweeps a liquid-crystal
/// hardware-accelerated reflection across views.
final class SheenOverlayView: NSView {
    
    private let sheenLayer = CAGradientLayer()
    private static let sweepKey = "liquidCrystalSweep"
    private static let tilt: CGFloat = 18 * .pi / 180
    private static var beamWidth: CGFloat { 130 * Constants.menuScale }

    static func sweepMargin(for height: CGFloat) -> CGFloat {
        (beamWidth / 2 + sin(tilt) * height / 2) / cos(tilt) + 10 * Constants.menuScale
    }
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupLayer()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupLayer()
    }
    
    private func setupLayer() {
        wantsLayer = true
        layer?.masksToBounds = true
        
        sheenLayer.startPoint = CGPoint(x: 0, y: 0.5)
        sheenLayer.endPoint = CGPoint(x: 1, y: 0.5)
        sheenLayer.opacity = 0
        layer?.addSublayer(sheenLayer)
    }
    
    // Transparent to all user interactions (clicks, hovers, scrolls pass through)
    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }
    
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            sheenLayer.removeAnimation(forKey: Self.sweepKey)
        }
    }
    
    /// Sweeps a liquid-crystal reflection band across this view.
    /// - Parameters:
    ///   - delay: Time delay before the sweep begins (relative to current time).
    ///   - duration: Active duration of the sweep across this view.
    ///   - startX: Local starting X coordinate for the beam center.
    ///   - endX: Local ending X coordinate for the beam center.
    func sweep(delay: TimeInterval, duration: TimeInterval, startX: CGFloat, endX: CGFloat) {
        guard window != nil, bounds.width > 0, bounds.height > 0, duration > 0,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let layerHeight = (bounds.height + Self.beamWidth * sin(Self.tilt)) / cos(Self.tilt)
        sheenLayer.bounds = CGRect(x: 0, y: 0, width: Self.beamWidth, height: layerHeight)
        sheenLayer.transform = CATransform3DMakeRotation(-Self.tilt, 0, 0, 1)
        
        let midY = bounds.height / 2.0
        let startPoint = CGPoint(x: startX, y: midY)
        let endPoint = CGPoint(x: endX, y: midY)
        
        sheenLayer.position = startPoint
        sheenLayer.opacity = 0.0
        
        // A narrow highlight with a wider, cool-toned falloff on one side.
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let contrast: CGFloat = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 0.5 : 1
        let peakAlpha: CGFloat = (isDark ? 0.16 : 0.20) * contrast
        let diffuseColor = NSColor(srgbRed: 0.86, green: 0.94, blue: 1, alpha: 1)
        sheenLayer.colors = [
            diffuseColor.withAlphaComponent(0).cgColor,
            diffuseColor.withAlphaComponent(peakAlpha * 0.15).cgColor,
            diffuseColor.withAlphaComponent(peakAlpha * 0.42).cgColor,
            NSColor.white.withAlphaComponent(peakAlpha).cgColor,
            diffuseColor.withAlphaComponent(peakAlpha * 0.40).cgColor,
            diffuseColor.withAlphaComponent(peakAlpha * 0.08).cgColor,
            diffuseColor.withAlphaComponent(0).cgColor
        ]
        sheenLayer.locations = [0, 0.20, 0.40, 0.52, 0.59, 0.73, 1]

        let group = CAAnimationGroup()
        group.beginTime = sheenLayer.convertTime(CACurrentMediaTime() + delay, from: nil)
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(name: .linear)

        let posAnim = CABasicAnimation(keyPath: "position")
        posAnim.duration = duration
        posAnim.fromValue = NSValue(point: startPoint)
        posAnim.toValue = NSValue(point: endPoint)
        
        let opacityAnim = CAKeyframeAnimation(keyPath: "opacity")
        opacityAnim.duration = duration
        opacityAnim.values = [0.0, 1.0, 1.0, 0.0]
        opacityAnim.keyTimes = [0.0, 0.05, 0.95, 1.0]
        
        group.animations = [posAnim, opacityAnim]
        
        sheenLayer.add(group, forKey: Self.sweepKey)
        CATransaction.commit()
    }
    
    /// Compatibility helper to trigger a full local sweep across this view.
    func triggerSheen(duration: TimeInterval = 1.0) {
        let margin = Self.sweepMargin(for: bounds.height)
        sweep(delay: 0, duration: duration, startX: -margin, endX: bounds.width + margin)
    }
}
