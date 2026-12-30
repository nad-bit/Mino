import Cocoa

/// Custom vector icon generator for Mino's signature Feline Eye menu bar icon.
/// Native Bézier paths ensure subpixel rendering, resolution independence,
/// and automatic adaptation to macOS menu bar appearance.
enum FelineEyeIcon {
    
    /// Generates the signature Feline Eye icon for the macOS menu bar or UI dialogs.
    /// - Parameters:
    ///   - size: Canvas size (defaults to 18x16 pt for menu bar).
    ///   - hasUpdates: When `true`, the vertical slit pupil lights up in alert red and widens.
    ///                 When `false`, returns a template image for automatic theme adaptation.
    static func createIcon(size: NSSize = NSSize(width: 18, height: 16), hasUpdates: Bool = false, filled: Bool = false) -> NSImage {
        let img = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            
            if filled {
                drawSolid(center: CGPoint(x: bounds.midX, y: bounds.midY),
                          scale: min(bounds.width / 18, bounds.height / 16),
                          flipped: false, color: hasUpdates ? .systemRed : .labelColor)
                return true
            }

            ctx.saveGState()
            let scaleX = bounds.width / 18.0
            let scaleY = bounds.height / 16.0
            ctx.scaleBy(x: scaleX, y: scaleY)
            
            // 1. Cat Eye Contour (Variant 2: Feline Tilt with subtle 1.6pt upward lift)
            let eyePath = contourPath()
            
            eyePath.lineWidth = 1.35
            eyePath.lineCapStyle = .round
            eyePath.lineJoinStyle = .round
            
            NSColor.labelColor.setStroke()
            eyePath.stroke()
            
            // 2. Feline Slit Pupil (Vertical ahusada / elliptical spindle)
            // Generous width for striking feline look: 2.6pt idle, 4.8pt active red
            let pupilPath = Self.pupilPath(width: hasUpdates ? 4.8 : 2.6, height: 7)
            if hasUpdates {
                NSColor.systemRed.setFill()
            } else {
                NSColor.labelColor.withAlphaComponent(0.85).setFill()
            }
            pupilPath.fill()
            
            ctx.restoreGState()
            return true
        }
        
        // Template mode allows macOS to handle light/dark mode and selection tinting.
        // When active (hasUpdates = true), isTemplate is false so the red pupil pops.
        img.isTemplate = !hasUpdates
        return img
    }
    
    /// Generates the Feline Eye icon with a diagonal slash for transition animations and error states.
    static func createSlashIcon(size: NSSize = NSSize(width: 18, height: 16)) -> NSImage {
        let img = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            
            ctx.saveGState()
            let scaleX = bounds.width / 18.0
            let scaleY = bounds.height / 16.0
            ctx.scaleBy(x: scaleX, y: scaleY)
            
            let eyePath = contourPath()
            
            eyePath.lineWidth = 1.35
            eyePath.lineCapStyle = .round
            eyePath.lineJoinStyle = .round
            
            NSColor.labelColor.setStroke()
            eyePath.stroke()
            
            // Pupil
            let pupilPath = Self.pupilPath(width: 2.6, height: 7)
            NSColor.labelColor.withAlphaComponent(0.85).setFill()
            pupilPath.fill()
            
            // Diagonal Slash
            let slash = NSBezierPath()
            slash.move(to: CGPoint(x: 3.5, y: 14.5))
            slash.line(to: CGPoint(x: 14.5, y: 1.5))
            slash.lineWidth = 1.4
            slash.lineCapStyle = .round
            NSColor.labelColor.setStroke()
            slash.stroke()
            
            ctx.restoreGState()
            return true
        }
        img.isTemplate = true
        return img
    }
    
    static func contourPath() -> NSBezierPath {
        let path = NSBezierPath()
        let left = CGPoint(x: 1.5, y: 7.2)
        let right = CGPoint(x: 16.5, y: 8.8)
        path.move(to: left)
        path.curve(to: right,
                   controlPoint1: CGPoint(x: 6.0, y: 14.8),
                   controlPoint2: CGPoint(x: 12.5, y: 14.8))
        path.curve(to: left,
                   controlPoint1: CGPoint(x: 12.0, y: 2.2),
                   controlPoint2: CGPoint(x: 6.0, y: 1.2))
        path.close()
        return path
    }

    static func pupilOffset(toward point: CGPoint, in bounds: CGRect, flipped: Bool) -> CGPoint {
        let dx = point.x - bounds.midX
        let dy = flipped ? bounds.midY - point.y : point.y - bounds.midY
        let distance = max(hypot(dx, dy), bounds.width * 0.16, 1)
        return CGPoint(x: 2.05 * dx / distance, y: 0.65 * dy / distance)
    }

    static func drawSolid(center: CGPoint, scale: CGFloat, flipped: Bool, color: NSColor,
                          pupilOffset: CGPoint = .zero, openness: CGFloat = 1, rotation: CGFloat = 0) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: rotation)
        context.scaleBy(x: scale, y: (flipped ? -scale : scale) * openness)
        context.translateBy(x: -9, y: -8)

        let eye = contourPath()
        eye.addClip()
        eye.append(pupilPath(center: CGPoint(x: 9 + pupilOffset.x, y: 8.18 + pupilOffset.y),
                             width: 3.2, height: 9.2 - abs(pupilOffset.x) * 0.45))
        eye.windingRule = .evenOdd
        color.setFill()
        eye.fill()
    }

    static func pupilPath(center: CGPoint = CGPoint(x: 9, y: 8.18), width: CGFloat, height: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        let top = CGPoint(x: center.x, y: center.y + height / 2)
        let bottom = CGPoint(x: center.x, y: center.y - height / 2)
        let halfWidth = width / 2
        
        path.move(to: top)
        path.curve(to: bottom,
                   controlPoint1: CGPoint(x: center.x + halfWidth * 1.3, y: center.y + height * 0.15),
                   controlPoint2: CGPoint(x: center.x + halfWidth * 1.3, y: center.y - height * 0.15))
        path.curve(to: top,
                   controlPoint1: CGPoint(x: center.x - halfWidth * 1.3, y: center.y - height * 0.15),
                   controlPoint2: CGPoint(x: center.x - halfWidth * 1.3, y: center.y + height * 0.15))
        path.close()
        return path
    }
}
