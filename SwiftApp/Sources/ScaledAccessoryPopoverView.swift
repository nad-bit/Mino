import Cocoa

/// Measures the native controls at their presentation size while keeping fixed spacing.
@MainActor
class ScaledAccessoryPopoverView: NSView {
    let content = NSView()
    private let baseWidth: CGFloat
    private var horizontalPadding: CGFloat = 0
    private var contentWidth: NSLayoutConstraint?
    private var updateControls: ((CGFloat) -> Void)?

    override init(frame: NSRect) {
        baseWidth = frame.width
        super.init(frame: frame)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configureLayout(horizontalPadding: CGFloat, updateControls: @escaping (CGFloat) -> Void) {
        self.horizontalPadding = horizontalPadding
        self.updateControls = updateControls
        let width = content.widthAnchor.constraint(equalToConstant: baseWidth)
        width.isActive = true
        contentWidth = width
    }

    func preferredSize(availableSize: NSSize?) -> NSSize {
        let interiorWidth = baseWidth - horizontalPadding
        let widthLimit = availableSize?.width ?? .infinity
        let heightLimit = availableSize?.height ?? .infinity
        var scale = max(0.1, min(Constants.menuScale, (widthLimit - horizontalPadding) / interiorWidth))

        for _ in 0..<8 {
            let width = min(widthLimit, ceil(horizontalPadding + interiorWidth * scale))
            contentWidth?.constant = width
            updateControls?(scale)
            let height = ceil(content.fittingSize.height)
            if height <= heightLimit || scale <= 0.1 {
                return NSSize(width: width, height: min(height, heightLimit))
            }
            scale = max(0.1, scale * heightLimit / height)
        }
        let width = min(widthLimit, ceil(horizontalPadding + interiorWidth * scale))
        contentWidth?.constant = width
        updateControls?(scale)
        return NSSize(width: width, height: min(heightLimit, ceil(content.fittingSize.height)))
    }
}
