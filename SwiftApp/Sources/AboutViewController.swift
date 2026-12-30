import Cocoa

class AboutViewController: NSViewController {
    private let iconView = AboutEyeButton(frame: .zero)
    var onEyeGreeting: (() -> Void)?
    private var blinkTimer: Timer?

    func setRefreshing(_ refreshing: Bool) { iconView.setRefreshing(refreshing) }
    
    class AboutView: ScaledAccessoryPopoverView {
        override var acceptsFirstResponder: Bool { true }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
               event.charactersIgnoringModifiers?.lowercased() == "t",
               let delegate = NSApp.delegate as? AppDelegate {
                return delegate.handleGlobalShortcuts(with: event)
            }
            return super.performKeyEquivalent(with: event)
        }
    }
    
    class HoverablePillView: NSView {
        var onHover: ((Bool) -> Void)?
        var isClickable = false
        private var trackingArea: NSTrackingArea?
        
        override func resetCursorRects() {
            if isClickable {
                addCursorRect(bounds, cursor: .pointingHand)
            }
        }
        
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let old = trackingArea { removeTrackingArea(old) }
            let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
            addTrackingArea(area)
            trackingArea = area
        }
        
        override func mouseEntered(with event: NSEvent) {
            if isClickable {
                onHover?(true)
            }
        }
        
        override func mouseExited(with event: NSEvent) {
            if isClickable {
                onHover?(false)
            }
        }
    }
    
    override func loadView() {
        let container = AboutView(frame: NSRect(x: 0, y: 0, width: 280, height: 380))
        self.view = container
        let content = container.content
        
        // The NSPopover container provides native translucent material automatically,
        // matching Preferences and Notes windows — no manual NSVisualEffectView needed.
        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .centerX
        mainStack.spacing = 24
        mainStack.edgeInsets = NSEdgeInsets(top: 40, left: 30, bottom: 40, right: 30)
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(mainStack)
        
        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: content.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        
        // --- Identity Group (Icon + Name) ---
        let identityStack = NSStackView()
        identityStack.orientation = .vertical
        identityStack.spacing = 16
        identityStack.alignment = .centerX
        
        iconView.onGreeting = { [weak self] in self?.onEyeGreeting?() }
        iconView.translatesAutoresizingMaskIntoConstraints = false
        let iconWidth = iconView.widthAnchor.constraint(equalToConstant: 100)
        let iconHeight = iconView.heightAnchor.constraint(equalToConstant: 100)
        NSLayoutConstraint.activate([iconWidth, iconHeight])
        identityStack.addArrangedSubview(iconView)
        
        let namePill = createPill(text: "Mino", color: .systemBlue, fontSize: 18, isClickable: true)
        namePill.toolTip = "https://github.com/nad-bit/Mino"
        let nameClick = NSClickGestureRecognizer(target: self, action: #selector(openGitHub))
        namePill.addGestureRecognizer(nameClick)
        identityStack.addArrangedSubview(namePill)
        
        mainStack.addArrangedSubview(identityStack)
        
        // --- Info Group (Version + Credits) ---
        let infoStack = NSStackView()
        infoStack.orientation = .vertical
        infoStack.spacing = 8
        infoStack.alignment = .centerX
        
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "???"
        
        // Version "Combo" Pill
        let versionLabel = createPill(text: "\(Translations.get("versionTitle")) \(version)", color: .systemOrange.withAlphaComponent(0.8), fontSize: 11)
        infoStack.addArrangedSubview(versionLabel)
        
        // Author Pill
        let authorPill = createPill(text: "nad", color: .secondaryLabelColor, fontSize: 10)
        infoStack.addArrangedSubview(authorPill)
        
        mainStack.addArrangedSubview(infoStack)
        let labels: [(NSView, CGFloat)] = [(namePill, 18), (versionLabel, 11), (authorPill, 10)]
        container.configureLayout(horizontalPadding: 60) { scale in
            iconWidth.constant = 100 * scale
            iconHeight.constant = 100 * scale
            for (pill, pointSize) in labels {
                (pill.subviews.first as? NSTextField)?.font = .systemFont(ofSize: pointSize * scale, weight: .bold)
            }
        }
    }
    
    override func viewWillAppear() {
        super.viewWillAppear()
        if preferredContentSize == .zero, let root = view as? ScaledAccessoryPopoverView {
            preferredContentSize = root.preferredSize(availableSize: nil)
        }
    }
    
    override func viewDidAppear() {
        super.viewDidAppear()
        self.view.window?.makeFirstResponder(self.view)
        blinkTimer?.invalidate()
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                self.iconView.blinkIfIdle()
            }
        }
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        blinkTimer?.invalidate()
        blinkTimer = nil
        iconView.stopReaction()
        iconView.setRefreshing(false)
    }
    
    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/nad-bit/Mino") {
            NSWorkspace.shared.open(url)
        }
    }
    
    private func createPill(text: String, color: NSColor, fontSize: CGFloat = 11, isClickable: Bool = false) -> NSView {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: fontSize, weight: .bold)
        field.textColor = .white
        field.translatesAutoresizingMaskIntoConstraints = false
        
        let container = HoverablePillView()
        container.isClickable = isClickable
        container.wantsLayer = true
        container.layer?.backgroundColor = color.cgColor
        container.layer?.cornerRadius = 10
        container.translatesAutoresizingMaskIntoConstraints = false
        
        if isClickable {
            container.onHover = { [weak container] isHovered in
                container?.layer?.backgroundColor = isHovered ? color.withAlphaComponent(0.8).cgColor : color.cgColor
            }
        }
        
        container.addSubview(field)
        
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            field.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4),
            field.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            field.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14)
        ])
        
        return container
    }
    
    override func cancelOperation(_ sender: Any?) {
        if let popover = (NSApp.delegate as? AppDelegate)?.aboutPopover {
            popover.close()
        }
    }
}
