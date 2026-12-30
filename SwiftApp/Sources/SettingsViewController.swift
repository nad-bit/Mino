import Cocoa

class SettingsView: NSView {
    weak var viewController: SettingsViewController?
    var onAppearanceChanged: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    
    override func cancelOperation(_ sender: Any?) {
        if let popover = (NSApp.delegate as? AppDelegate)?.settingsPopover {
            popover.close()
        }
    }
    
    override func keyDown(with event: NSEvent) {
        if let vc = viewController, vc.handleKeyDown(with: event) {
            return
        }
        if let appDelegate = NSApp.delegate as? AppDelegate, appDelegate.handleGlobalShortcuts(with: event) {
            return
        }
        super.keyDown(with: event)
    }
    
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let vc = viewController, vc.handleKeyDown(with: event) {
            return true
        }
        if let appDelegate = NSApp.delegate as? AppDelegate, appDelegate.handleGlobalShortcuts(with: event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChanged?()
    }
}

private final class SettingsFormView: NSView {
    override var isFlipped: Bool { true }
}

private let menuPreferenceSegmentWidth: CGFloat = 38

final class TextSizePickerView: NSSegmentedControl {
    let valueLabel = NSTextField(labelWithString: "")
    var onDecrease: (() -> Void)?
    var onIncrease: (() -> Void)?
    private let keyboardHighlightLayer = CALayer()
    private var keyboardHighlightReset: DispatchWorkItem?
    private(set) var keyboardHighlightedSegment: Int?

    override init(frame: NSRect) {
        super.init(frame: frame)
        setupSegments()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSegments()
    }

    private func setupSegments() {
        segmentCount = 3
        segmentStyle = .rounded
        trackingMode = .momentary
        focusRingType = .none
        wantsLayer = true
        keyboardHighlightLayer.cornerRadius = 5
        keyboardHighlightLayer.isHidden = true
        layer?.addSublayer(keyboardHighlightLayer)

        updatePresentation(scale: 1, controlSize: .regular)
        setEnabled(false, forSegment: 1)

        // A separate read-only label keeps the value readable on the inactive middle segment.
        valueLabel.alignment = .center
        valueLabel.textColor = .labelColor
        valueLabel.setAccessibilityLabel(Translations.get("textSizeLabel"))
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(valueLabel)
        NSLayoutConstraint.activate([
            valueLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            valueLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        target = self
        action = #selector(segmentPressed)
    }

    func updatePresentation(scale: CGFloat, controlSize: NSControl.ControlSize) {
        self.controlSize = controlSize
        let smallImage = NSImage(systemSymbolName: "textformat", accessibilityDescription: Translations.get("textSizeSmall"))
        let largeImage = NSImage(systemSymbolName: "textformat", accessibilityDescription: Translations.get("textSizeLarge"))
        setImage(smallImage?.withSymbolConfiguration(.init(pointSize: 10 * scale, weight: .regular)), forSegment: 0)
        setImage(largeImage?.withSymbolConfiguration(.init(pointSize: 15 * scale, weight: .regular)), forSegment: 2)
        for segment in 0..<segmentCount {
            setWidth(menuPreferenceSegmentWidth * scale, forSegment: segment)
        }
        valueLabel.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize * scale, weight: .regular)
    }

    @objc private func segmentPressed() {
        switch selectedSegment {
        case 0: adjust(by: -1)
        case 2: adjust(by: 1)
        default: break
        }
    }

    func adjust(by delta: Int) {
        guard isEnabled, isEnabled(forSegment: delta < 0 ? 0 : 2) else { return }
        if delta < 0 {
            onDecrease?()
        } else {
            onIncrease?()
        }
    }

    func pressAdjustmentKey(by delta: Int) {
        let segment = delta < 0 ? 0 : 2
        guard isEnabled, isEnabled(forSegment: segment) else { return }

        keyboardHighlightReset?.cancel()
        keyboardHighlightedSegment = segment
        let visualSegment = userInterfaceLayoutDirection == .rightToLeft ? segmentCount - 1 - segment : segment
        let width = bounds.width / CGFloat(segmentCount)
        let frame = CGRect(x: bounds.minX + CGFloat(visualSegment) * width, y: bounds.minY,
                           width: width, height: bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        keyboardHighlightLayer.frame = frame.insetBy(dx: 2, dy: 2)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            keyboardHighlightLayer.backgroundColor = NSColor.labelColor.withAlphaComponent(0.18).cgColor
        }
        keyboardHighlightLayer.isHidden = false
        CATransaction.commit()

        let reset = DispatchWorkItem { [weak self] in
            self?.keyboardHighlightedSegment = nil
            self?.keyboardHighlightLayer.isHidden = true
            self?.keyboardHighlightReset = nil
        }
        keyboardHighlightReset = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: reset)
        adjust(by: delta)
    }

    func setValue(_ value: Int) {
        valueLabel.stringValue = "\(value)"
    }

    func setEnabled(canDecrease: Bool, canIncrease: Bool) {
        setEnabled(canDecrease, forSegment: 0)
        setEnabled(canIncrease, forSegment: 2)
    }
}

@MainActor
class SettingsViewController: NSViewController, NSTextFieldDelegate, OAuthWindowDelegate {
    private static let formMargin: CGFloat = 16
    private static let cardInset: CGFloat = 14
    private static let baseCardWidth: CGFloat = 440
    
    let tokenStatusLabel = NSTextField(labelWithString: "")
    private let tokenBadge = RateLimitBadge()
    let tokenConnectBtn = NSButton(title: Translations.get("connectGitHub"), target: nil, action: nil)
    let tokenDeleteBtn = NSButton(title: Translations.get("deleteToken"), target: nil, action: nil)
    private var oauthWindowController: OAuthWindowController?
    
    let intervalLabel = NSTextField(labelWithString: "")
    let intervalSlider = NSSlider()
    var initialIntervalHours: Int = 1
    
    let loginSwitch = NSSwitch()
    let shortcutBtn = ShortcutRecorderButton()
    let ownerCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let ownerLabel = NSTextField(labelWithString: "")
    private let newIndicatorLabel = NSTextField(labelWithString: "")
    let newIndicatorStepper = NSStepper()
    let statusEyeSegment = NSSegmentedControl()
    let sortSegment = NSSegmentedControl()
    let layoutSegment = NSSegmentedControl()
    let textSizePicker = TextSizePickerView()
    
    var tempToken: String?
    private var isConfirmingDelete = false
    private var isUpdatingSelf = false
    
    // Debounce properties for saving settings
    private var intervalSaveWorkItem: DispatchWorkItem?
    private var indicatorSaveWorkItem: DispatchWorkItem?
    private var textSizeSaveWorkItem: DispatchWorkItem?
    private var generalSaveWorkItem: DispatchWorkItem?
    
    // Throttle properties for rate limit hover checks
    private var lastRateLimitFetchDate: Date?
    private var isFetchingRateLimit = false
    
    // Liquid-crystal reflection overlay
    private let sheenOverlay = SheenOverlayView()
    private var sheenCards: [NSBox] = []
    private let settingsForm = SettingsFormView()
    private let formScrollView = NSScrollView()
    private var cardWidths: [NSLayoutConstraint] = []
    private var badgeLabels: [NSTextField] = []
    private var sliderWidth: NSLayoutConstraint?
    private var presentationScale: CGFloat = 1
    private var availableScreenSize: NSSize?

    override func loadView() {
        let view = SettingsView(frame: NSRect(x: 0, y: 0, width: 480, height: 100))
        view.viewController = self
        view.onAppearanceChanged = { [weak self] in
            let hasToken = ConfigManager.shared.token != nil && !ConfigManager.shared.token!.isEmpty
            self?.updateTokenBadgeStyle(hasToken: hasToken)
        }
        self.view = view
        
        formScrollView.frame = view.bounds
        formScrollView.autoresizingMask = [.width, .height]
        formScrollView.drawsBackground = false
        formScrollView.autohidesScrollers = true
        formScrollView.documentView = settingsForm
        view.addSubview(formScrollView)
        setupUI()
        let clip = formScrollView.contentView
        clip.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(updateSheenMask),
                                               name: NSView.boundsDidChangeNotification, object: clip)

        // A shared beam behind the controls is clipped to the individual cards.
        sheenOverlay.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sheenOverlay, positioned: .below, relativeTo: view.subviews.first)
        NSLayoutConstraint.activate([
            sheenOverlay.topAnchor.constraint(equalTo: view.topAnchor),
            sheenOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sheenOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sheenOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        loadCurrentSettings()
        NotificationCenter.default.addObserver(self, selector: #selector(configDidUpdate), name: Notification.Name("ConfigChanged"), object: nil)
    }
    
    override func viewWillAppear() {
        super.viewWillAppear()
        loadCurrentSettings()
        updateRateLimitToolTip()
    }
    
    override func viewDidAppear() {
        super.viewDidAppear()
        clearControlFocus()
        self.view.window?.makeFirstResponder(self.view)
    }
    
    override func viewWillDisappear() {
        super.viewWillDisappear()
        flushTextSizeChange()
    }

    // MARK: - Keyboard Navigation (Tab, Arrows, Space, Return)
    
    var focusableControls: [NSControl] {
        var controls: [NSControl] = []
        
        // 1. Token (Connect or Delete, whichever is visible)
        if !tokenDeleteBtn.isHidden {
            controls.append(tokenDeleteBtn)
        } else if !tokenConnectBtn.isHidden {
            controls.append(tokenConnectBtn)
        }
        
        // 2. Menu Layout Segment
        controls.append(statusEyeSegment)
        controls.append(layoutSegment)
        
        // 3. Text Size Picker Segment
        controls.append(textSizePicker)
        
        // 4. Sort Segment
        controls.append(sortSegment)
        
        // 5. New Indicator Stepper
        controls.append(newIndicatorStepper)
        
        // 6. Show Owner Checkbox
        controls.append(ownerCheckbox)
        
        // 7. Refresh Interval Slider
        controls.append(intervalSlider)
        
        // 8. Global Shortcut Button
        controls.append(shortcutBtn)
        
        // 9. Startup Switch
        controls.append(loginSwitch)
        
        return controls.filter { $0.isEnabled && !$0.isHidden }
    }
    
    private(set) var focusedControlIndex: Int? {
        didSet {
            let controls = focusableControls
            for (i, control) in controls.enumerated() {
                control.wantsLayer = true
                if i == focusedControlIndex {
                    control.layer?.borderWidth = 2.0
                    control.layer?.borderColor = NSColor.controlAccentColor.cgColor
                    control.layer?.cornerRadius = (control is NSButton || control is NSSwitch) ? 6 : 4
                } else {
                    control.layer?.borderWidth = 0.0
                    control.layer?.borderColor = nil
                }
            }
        }
    }
    
    func focusControl(at index: Int) {
        let controls = focusableControls
        guard index >= 0 && index < controls.count else { return }
        focusedControlIndex = index
        let control = controls[index]
        self.view.window?.makeFirstResponder(control)
        control.scrollToVisible(control.bounds)
    }
    
    func clearControlFocus() {
        focusedControlIndex = nil
    }
    
    func handleKeyDown(with event: NSEvent) -> Bool {
        // 1. ESC -> Close popover
        if event.keyCode == 53 {
            if let popover = (NSApp.delegate as? AppDelegate)?.settingsPopover {
                popover.close()
                return true
            }
        }
        
        let controls = focusableControls
        guard !controls.isEmpty else { return false }
        
        // 2. TAB (keyCode 48) -> cycle focus
        if event.keyCode == 48 {
            let isShift = event.modifierFlags.contains(.shift)
            let direction = isShift ? -1 : 1
            if let current = focusedControlIndex {
                let next = (current + direction + controls.count) % controls.count
                focusControl(at: next)
            } else {
                focusControl(at: direction > 0 ? 0 : controls.count - 1)
            }
            return true
        }
        
        // If a control is focused, handle contextual action keys (Player 2: WASD + Space)
        guard let currentIdx = focusedControlIndex, currentIdx < controls.count else {
            return false
        }
        
        let control = controls[currentIdx]
        
        switch event.keyCode {
        case 49: // Space (49) -> Toggle / Click / Select
            if let btn = control as? ShortcutRecorderButton {
                if !btn.isRecording {
                    btn.startRecording()
                } else {
                    btn.stopRecording(cancelled: true)
                }
                return true
            } else if let btn = control as? NSButton {
                if btn == ownerCheckbox {
                    btn.state = (btn.state == .on ? .off : .on)
                    toggleOwner(btn)
                } else {
                    btn.performClick(nil)
                }
                return true
            } else if let sw = control as? NSSwitch {
                sw.state = (sw.state == .on ? .off : .on)
                toggleLogin(sw)
                return true
            } else if control is TextSizePickerView {
                return false
            } else if let seg = control as? NSSegmentedControl {
                if seg == sortSegment || seg == statusEyeSegment {
                    seg.selectedSegment = (seg.selectedSegment == 0 ? 1 : 0)
                    seg.sendAction(seg.action, to: seg.target)
                    return true
                } else if seg == layoutSegment {
                    seg.selectedSegment = (seg.selectedSegment + 1) % seg.segmentCount
                    seg.sendAction(seg.action, to: seg.target)
                    return true
                }
            }
            
        case 0: // 'A' key (WASD Left)
            if let picker = control as? TextSizePickerView {
                picker.pressAdjustmentKey(by: -1)
                return true
            } else if let seg = control as? NSSegmentedControl {
                if seg.selectedSegment > 0 {
                    seg.selectedSegment -= 1
                    seg.sendAction(seg.action, to: seg.target)
                    return true
                }
            } else if let slider = control as? NSSlider {
                slider.doubleValue = max(slider.minValue, slider.doubleValue - 1)
                intervalChanged(slider)
                return true
            } else if let stepper = control as? NSStepper {
                stepper.integerValue = max(0, stepper.integerValue - 1)
                indicatorDaysChanged(stepper)
                return true
            }
            
        case 2: // 'D' key (WASD Right)
            if let picker = control as? TextSizePickerView {
                picker.pressAdjustmentKey(by: 1)
                return true
            } else if let seg = control as? NSSegmentedControl {
                if seg.selectedSegment < seg.segmentCount - 1 {
                    seg.selectedSegment += 1
                    seg.sendAction(seg.action, to: seg.target)
                    return true
                }
            } else if let slider = control as? NSSlider {
                slider.doubleValue = min(slider.maxValue, slider.doubleValue + 1)
                intervalChanged(slider)
                return true
            } else if let stepper = control as? NSStepper {
                stepper.integerValue = min(30, stepper.integerValue + 1)
                indicatorDaysChanged(stepper)
                return true
            }
            
        case 13: // 'W' key (WASD Up)
            if let picker = control as? TextSizePickerView {
                picker.pressAdjustmentKey(by: 1)
                return true
            } else if let slider = control as? NSSlider {
                slider.doubleValue = min(slider.maxValue, slider.doubleValue + 1)
                intervalChanged(slider)
                return true
            } else if let stepper = control as? NSStepper {
                stepper.integerValue = min(30, stepper.integerValue + 1)
                indicatorDaysChanged(stepper)
                return true
            }
            
        case 1: // 'S' key (WASD Down)
            if let picker = control as? TextSizePickerView {
                picker.pressAdjustmentKey(by: -1)
                return true
            } else if let slider = control as? NSSlider {
                slider.doubleValue = max(slider.minValue, slider.doubleValue - 1)
                intervalChanged(slider)
                return true
            } else if let stepper = control as? NSStepper {
                stepper.integerValue = max(0, stepper.integerValue - 1)
                indicatorDaysChanged(stepper)
                return true
            }
            
        default:
            break
        }
        
        // Unhandled keys (Arrows 123-126, Return 36, etc.) return false
        // so Player 1 can navigate and launch actions on the main repo list!
        return false
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func configDidUpdate() {
        guard !isUpdatingSelf else { return }
        DispatchQueue.main.async {
            self.loadCurrentSettings()
        }
    }
    
    private func setupUI() {
        let contentView = settingsForm
        
        let stackView = NSStackView()
        stackView.orientation = .vertical
        stackView.alignment = .centerX
        stackView.spacing = 12
        stackView.detachesHiddenViews = true
        let margin = Self.formMargin
        stackView.edgeInsets = NSEdgeInsets(top: margin, left: margin, bottom: margin, right: margin)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stackView)
        
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: contentView.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        
        // Adjust alignment for the rest of the form
        let formStack = NSStackView()
        formStack.orientation = .vertical
        formStack.alignment = .centerX
        formStack.spacing = 14
        formStack.detachesHiddenViews = true
        formStack.translatesAutoresizingMaskIntoConstraints = false
        stackView.addArrangedSubview(formStack)
        formStack.widthAnchor.constraint(equalTo: stackView.widthAnchor, constant: -2 * margin).isActive = true
        
        // --- 1. Token Section ---
        let tokenStack = createInnerStack()
        
        tokenBadge.onHoverEntered = { [weak self] in
            self?.updateRateLimitToolTip()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(rateLimitUpdated(_:)), name: Notification.Name("RateLimitUpdated"), object: nil)
        
        tokenStatusLabel.textColor = .secondaryLabelColor
        tokenStatusLabel.font = .systemFont(ofSize: 10, weight: .bold)
        tokenStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        
        tokenBadge.wantsLayer = true
        tokenBadge.layer?.cornerRadius = 5
        tokenBadge.translatesAutoresizingMaskIntoConstraints = false
        tokenBadge.addSubview(tokenStatusLabel)
        
        NSLayoutConstraint.activate([
            tokenStatusLabel.topAnchor.constraint(equalTo: tokenBadge.topAnchor, constant: 2),
            tokenStatusLabel.bottomAnchor.constraint(equalTo: tokenBadge.bottomAnchor, constant: -2),
            tokenStatusLabel.leadingAnchor.constraint(equalTo: tokenBadge.leadingAnchor, constant: 7),
            tokenStatusLabel.trailingAnchor.constraint(equalTo: tokenBadge.trailingAnchor, constant: -7)
        ])
        
        tokenConnectBtn.target = self
        tokenConnectBtn.action = #selector(startOAuth(_:))
        styleButtonAsBadge(tokenConnectBtn, titleKey: "connectOnly")
        
        tokenDeleteBtn.target = self
        tokenDeleteBtn.action = #selector(deleteToken(_:))
        styleButtonAsBadge(tokenDeleteBtn, titleKey: "deleteOnly")
        
        addSettingsRow(to: tokenStack, label: tokenBadge, controls: [tokenConnectBtn, tokenDeleteBtn])
        
        formStack.addArrangedSubview(createGroupBox(for: tokenStack))
        
        let eyeStack = createInnerStack()
        statusEyeSegment.segmentCount = 2
        statusEyeSegment.segmentStyle = .rounded
        statusEyeSegment.target = self
        statusEyeSegment.action = #selector(statusEyeChanged(_:))
        updateStatusEyeSegments(scale: 1)
        let eyeLabel = NSTextField(labelWithString: Translations.get("statusEyeStyle"))
        statusEyeSegment.setAccessibilityLabel(eyeLabel.stringValue)
        addSettingsRow(to: eyeStack, label: eyeLabel, controls: [statusEyeSegment], fillsWidth: true)
        formStack.addArrangedSubview(createGroupBox(for: eyeStack))

        // --- 2. Menu Settings Section ---
        let menuStack = createInnerStack()
        menuStack.spacing = 12 // Consistent spacing
        
        let layoutLabel = NSTextField(labelWithString: Translations.get("layoutLabel"))
        layoutSegment.segmentCount = 3
        layoutSegment.setImage(NSImage(systemSymbolName: "list.bullet", accessibilityDescription: "Columns"), forSegment: 0)
        layoutSegment.setImage(NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "Cards"), forSegment: 1)
        layoutSegment.setImage(NSImage(systemSymbolName: "tag", accessibilityDescription: "Tags"), forSegment: 2)
        layoutSegment.segmentStyle = .rounded
        for i in 0..<3 { layoutSegment.setWidth(menuPreferenceSegmentWidth, forSegment: i) }
        layoutSegment.target = self
        layoutSegment.action = #selector(layoutChanged(_:))
        addSettingsRow(to: menuStack, label: layoutLabel, controls: [layoutSegment], fillsWidth: true)
        
        // Text Size Picker Row
        let textSizeRowLabel = NSTextField(labelWithString: Translations.get("textSizeLabel"))
        textSizePicker.onDecrease = { [weak self] in
            self?.changeTextSize(delta: -1)
        }
        textSizePicker.onIncrease = { [weak self] in
            self?.changeTextSize(delta: 1)
        }
        addSettingsRow(to: menuStack, label: textSizeRowLabel, controls: [textSizePicker], fillsWidth: true)
        
        // Sorting Row
        let sortLabel = NSTextField(labelWithString: Translations.get("sortLabel"))
        sortSegment.segmentCount = 2
        sortSegment.setImage(NSImage(systemSymbolName: "textformat.abc", accessibilityDescription: Translations.get("sortNameOnly")), forSegment: 0)
        sortSegment.setImage(NSImage(systemSymbolName: "clock", accessibilityDescription: Translations.get("sortDateOnly")), forSegment: 1)
        sortSegment.segmentStyle = .rounded
        sortSegment.target = self
        sortSegment.action = #selector(sortChanged(_:))
        addSettingsRow(to: menuStack, label: sortLabel, controls: [sortSegment])
        
        // Horizontal separator line inside the box
        let separatorLine = NSBox()
        separatorLine.boxType = .separator
        menuStack.addArrangedSubview(separatorLine)
        separatorLine.widthAnchor.constraint(equalTo: menuStack.widthAnchor).isActive = true
        
        // Binary Options Rows
        
        newIndicatorStepper.minValue = 0
        newIndicatorStepper.maxValue = 30
        newIndicatorStepper.valueWraps = false
        newIndicatorStepper.target = self
        newIndicatorStepper.action = #selector(indicatorDaysChanged(_:))
        newIndicatorStepper.controlSize = .small
        newIndicatorStepper.autorepeat = false
        
        ownerCheckbox.target = self
        ownerCheckbox.action = #selector(toggleOwner(_:))
        ownerCheckbox.title = ""
        ownerLabel.stringValue = Translations.get("showOwner")
        
        addSettingsRow(to: menuStack, label: newIndicatorLabel, controls: [newIndicatorStepper])
        addSettingsRow(to: menuStack, label: ownerLabel, controls: [ownerCheckbox])
        
        formStack.addArrangedSubview(createGroupBox(for: menuStack))
        
        // --- 3. Interval Section ---
        let intervalStack = createInnerStack()
        intervalSlider.minValue = 1
        intervalSlider.maxValue = 24
        intervalSlider.numberOfTickMarks = 24
        intervalSlider.allowsTickMarkValuesOnly = true
        intervalSlider.target = self
        intervalSlider.action = #selector(intervalChanged(_:))
        intervalSlider.translatesAutoresizingMaskIntoConstraints = false
        let sliderWidth = intervalSlider.widthAnchor.constraint(equalToConstant: 3 * menuPreferenceSegmentWidth)
        sliderWidth.isActive = true
        self.sliderWidth = sliderWidth
        
        addSettingsRow(to: intervalStack, label: intervalLabel, controls: [intervalSlider])
        
        formStack.addArrangedSubview(createGroupBox(for: intervalStack))
        
        // --- 3.5. Shortcut Section ---
        let shortcutStack = createInnerStack()
        let shortcutLabel = NSTextField(labelWithString: Translations.get("shortcutLabel"))
        
        shortcutBtn.onShortcutChanged = { keyCode, modifiers in
            GlobalHotkeyManager.shared.register(keyCode: keyCode, modifiers: modifiers)
        }
        
        addSettingsRow(to: shortcutStack, label: shortcutLabel, controls: [shortcutBtn])
        formStack.addArrangedSubview(createGroupBox(for: shortcutStack))
        
        // --- 4. Startup ---
        let startupStack = createInnerStack()
        let loginLabel = NSTextField(labelWithString: Translations.get("startAtLogin"))
        loginSwitch.target = self
        loginSwitch.action = #selector(toggleLogin(_:))
        addSettingsRow(to: startupStack, label: loginLabel, controls: [loginSwitch])
        formStack.addArrangedSubview(createGroupBox(for: startupStack))
    }
    
    func updateLayoutForScaleChange(availableSize: NSSize?) {
        availableScreenSize = availableSize
        _ = view
        updatePreferredContentSize()
    }

    func updatePreferredContentSize() {
        let outerPadding = 2 * Self.formMargin
        let cardPadding = 2 * Self.cardInset
        let baseContentWidth = Self.baseCardWidth - cardPadding
        let widthLimit = availableScreenSize?.width ?? .infinity
        let scale = max(1, min(Constants.menuScale, (widthLimit - outerPadding - cardPadding) / baseContentWidth))
        if scale != presentationScale { applyControlScale(scale) }

        let width = min(widthLimit, ceil(baseContentWidth * scale + cardPadding + outerPadding))
        // A legacy scrollbar occupies document space. Re-measure once it becomes necessary.
        let heightLimit = availableScreenSize?.height ?? .infinity
        var documentWidth = width
        cardWidths.forEach { $0.constant = max(1, documentWidth - outerPadding) }
        var height = ceil(settingsForm.fittingSize.height)
        formScrollView.hasVerticalScroller = height > heightLimit
        if formScrollView.hasVerticalScroller && formScrollView.scrollerStyle == .legacy {
            documentWidth -= NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
            cardWidths.forEach { $0.constant = max(1, documentWidth - outerPadding) }
            height = ceil(settingsForm.fittingSize.height)
        }
        settingsForm.setFrameSize(NSSize(width: documentWidth, height: height))
        settingsForm.layoutSubtreeIfNeeded()
        let targetSize = NSSize(width: width, height: min(height, heightLimit))
        preferredContentSize = targetSize
        if let popover = (NSApp.delegate as? AppDelegate)?.settingsPopover,
           popover.contentViewController === self, popover.contentSize != targetSize {
            popover.contentSize = targetSize
        }
    }

    private func applyControlScale(_ scale: CGFloat) {
        presentationScale = scale
        let font = NSFont.systemFont(ofSize: 10 * scale, weight: .bold)
        badgeLabels.forEach { $0.font = font }
        tokenStatusLabel.font = font
        for button in [tokenConnectBtn, tokenDeleteBtn] {
            let title = NSMutableAttributedString(attributedString: button.attributedTitle)
            title.addAttribute(.font, value: font, range: NSRange(location: 0, length: title.length))
            button.attributedTitle = title
            button.controlSize = badgeControlSize
        }

        shortcutBtn.presentationScale = scale
        shortcutBtn.presentationControlSize = badgeControlSize
        shortcutBtn.updateDisplay()
        newIndicatorStepper.controlSize = badgeControlSize

        let nativeSize: NSControl.ControlSize = scale >= 1.3 ? .large : .regular
        for control in [layoutSegment, sortSegment, statusEyeSegment] {
            control.controlSize = nativeSize
        }
        for (index, symbol) in ["list.bullet", "square.grid.2x2", "tag"].enumerated() {
            let label = layoutSegment.image(forSegment: index)?.accessibilityDescription
            layoutSegment.setImage(scaledSymbol(symbol, label: label, scale: scale), forSegment: index)
            layoutSegment.setWidth(menuPreferenceSegmentWidth * scale, forSegment: index)
        }
        sortSegment.setImage(scaledSymbol("textformat.abc", label: Translations.get("sortNameOnly"), scale: scale), forSegment: 0)
        sortSegment.setImage(scaledSymbol("clock", label: Translations.get("sortDateOnly"), scale: scale), forSegment: 1)
        updateStatusEyeSegments(scale: scale)
        textSizePicker.updatePresentation(scale: scale, controlSize: nativeSize)
        intervalSlider.controlSize = nativeSize
        sliderWidth?.constant = 3 * menuPreferenceSegmentWidth * scale
        loginSwitch.controlSize = nativeSize
        ownerCheckbox.controlSize = nativeSize
    }

    private func updateStatusEyeSegments(scale: CGFloat) {
        for (index, key) in ["statusEyeOutline", "statusEyeFilled"].enumerated() {
            let image = FelineEyeIcon.createIcon(size: NSSize(width: 18 * scale, height: 16 * scale), filled: index == 1)
            image.accessibilityDescription = Translations.get(key)
            statusEyeSegment.setImage(image, forSegment: index)
            statusEyeSegment.setToolTip(image.accessibilityDescription, forSegment: index)
            statusEyeSegment.setWidth(menuPreferenceSegmentWidth * scale, forSegment: index)
        }
    }

    @objc private func statusEyeChanged(_ sender: NSSegmentedControl) {
        ConfigManager.shared.modifyConfig { $0.filledStatusEye = sender.selectedSegment == 1 }
        (NSApp.delegate as? AppDelegate)?.updateStatusIcon(hasUpdates: UserDefaults.standard.bool(forKey: "HasUnreadPulse"))
    }

    private var badgeControlSize: NSControl.ControlSize {
        if presentationScale >= 1.5 { return .large }
        return presentationScale >= 1.2 ? .regular : .small
    }

    private func scaledSymbol(_ name: String, label: String?, scale: CGFloat) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: label)
        guard scale != 1 else { return image }
        return image?.withSymbolConfiguration(.init(pointSize: 13 * scale, weight: .regular))
    }
    
    private func updateTokenBadgeStyle(hasToken: Bool) {
        if hasToken {
            tokenStatusLabel.stringValue = Translations.get("connected").uppercased()
            let isDark = (view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
            let bgAlpha: CGFloat = isDark ? 0.28 : 0.38
            let borderAlpha: CGFloat = isDark ? 0.45 : 0.65
            
            tokenStatusLabel.textColor = isDark ? .systemGreen : NSColor(srgbRed: 0.10, green: 0.50, blue: 0.20, alpha: 1.0)
            tokenBadge.layer?.backgroundColor = NSColor.systemGreen.withAlphaComponent(bgAlpha).cgColor
            tokenBadge.layer?.borderColor = NSColor.systemGreen.withAlphaComponent(borderAlpha).cgColor
            tokenBadge.layer?.borderWidth = 0.5
            tokenConnectBtn.isHidden = true
            tokenDeleteBtn.isHidden = false
        } else {
            tokenStatusLabel.stringValue = Translations.get("configureToken").uppercased()
            tokenStatusLabel.textColor = .secondaryLabelColor
            tokenBadge.layer?.backgroundColor = nil
            tokenBadge.layer?.borderColor = nil
            tokenBadge.layer?.borderWidth = 0
            tokenConnectBtn.isHidden = false
            tokenDeleteBtn.isHidden = true
            tokenConnectBtn.isEnabled = true
        }
    }
    
    private func loadCurrentSettings() {
        // Load Token - two exclusive states
        let hasToken = ConfigManager.shared.token != nil && !ConfigManager.shared.token!.isEmpty
        
        updateTokenBadgeStyle(hasToken: hasToken)
        
        isConfirmingDelete = false
        styleButtonAsBadge(tokenDeleteBtn, titleKey: "deleteOnly")
        tokenDeleteBtn.contentTintColor = nil
        
        // Load Interval
        
        // Load Interval
        let mins = ConfigManager.shared.config.refreshMinutes
        initialIntervalHours = max(1, min(24, Int(ceil(Double(mins) / 60.0))))
        intervalSlider.integerValue = initialIntervalHours
        updateIntervalLabel()
        
        // Load Start at Login
        loginSwitch.state = isLoginItem() ? .on : .off
        
        // Load Shortcut
        shortcutBtn.presentationControlSize = badgeControlSize
        shortcutBtn.updateDisplay()
        
        // Load Owner
        ownerCheckbox.state = ConfigManager.shared.config.showOwner ? .on : .off
        
        // Load Sort By
        sortSegment.selectedSegment = (ConfigManager.shared.config.sortBy == "name") ? 0 : 1
        
        statusEyeSegment.selectedSegment = ConfigManager.shared.config.filledStatusEye == true ? 1 : 0

        // Load Layout
        let layout = ConfigManager.shared.config.menuLayout ?? "columns"
        let layoutIndex = ["columns", "cards", "tags"].firstIndex(of: layout) ?? 0
        layoutSegment.selectedSegment = layoutIndex
        
        // Load Text Size
        updateTextSizePicker()
        
        let showNewIndicator = ConfigManager.shared.config.showNewIndicator ?? true
        let days = ConfigManager.shared.config.newIndicatorDays ?? Constants.newReleaseThresholdDays
        newIndicatorStepper.integerValue = showNewIndicator ? days : 0
        updateIndicatorDaysLabel()
        
        updatePreferredContentSize()
        updateRateLimitToolTip()
    }
    
    @objc private func intervalChanged(_ sender: NSSlider) {
        updateIntervalLabel()
        
        // Cancel any pending save
        intervalSaveWorkItem?.cancel()
        
        // Create a new save action to run after the user stops modifying the slider
        let pendingSave = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.isUpdatingSelf = true
            let currentHours = self.intervalSlider.integerValue
            ConfigManager.shared.config.refreshMinutes = currentHours * 60
            ConfigManager.shared.saveConfig()
            
            self.initialIntervalHours = currentHours
            self.isUpdatingSelf = false
        }
        
        intervalSaveWorkItem = pendingSave
        DispatchQueue.main.asyncAfter(deadline: .now() + Constants.interactiveControlDelaySeconds, execute: pendingSave)
    }
    
    private func updateIntervalLabel() {
        let hours = intervalSlider.integerValue
        let unit = hours == 1 ? Translations.get("unitHour") : Translations.get("unitHoursPlural")
        intervalLabel.stringValue = Translations.get("intervalDynamic").format(with: ["hours": "\(hours)", "unit": unit]).uppercased()
    }
    
    @objc private func startOAuth(_ sender: NSButton) {
        // Prevent duplicate OAuth windows — bring the existing one to front
        if let existing = oauthWindowController, existing.window?.isVisible == true {
            existing.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        
        Task {
            do {
                let response = try await GitHubAuth.shared.requestDeviceCode()
                DispatchQueue.main.async {
                    // AUTO-COPY CODE to clipboard for convenience
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString(response.userCode, forType: .string)
                    
                    self.oauthWindowController = OAuthWindowController(
                        userCode: response.userCode,
                        verificationUri: response.verificationUri,
                        deviceCode: response.deviceCode,
                        interval: response.interval,
                        expiresIn: response.expiresIn
                    )
                    self.oauthWindowController?.delegate = self
                    
                    // Show as standalone window
                    self.oauthWindowController?.showWindow(nil)
                    NSApp.activate(ignoringOtherApps: true)
                }
            } catch {
                DispatchQueue.main.async {
                    sender.isEnabled = true
                    if let appDelegate = NSApp.delegate as? AppDelegate {
                        appDelegate.animateStatusIcon(with: .wiggle)
                    }
                    HUDPanel.shared.show(title: Translations.get("error"), subtitle: Translations.get("authError"))
                }
            }
        }
    }
    
    // MARK: - OAuthWindowDelegate
    func oauthFinished(token: String?) {
        self.oauthWindowController = nil
        self.tokenConnectBtn.isEnabled = true
        
        if let token = token {
            _ = ConfigManager.shared.saveTokenToKeychain(token)
            ConfigManager.shared.token = token
            GitHubAPI.shared.clearRateLimits()
            self.loadCurrentSettings()
            HUDPanel.shared.show(title: Translations.get("configureToken"), subtitle: Translations.get("tokenValidationSuccess"))
            if let delegate = NSApp.delegate as? AppDelegate {
                 delegate.triggerFullRefresh(nil)
            }
        } else {
            self.loadCurrentSettings()
        }
    }
    
    @objc private func deleteToken(_ sender: NSButton) {
        if !isConfirmingDelete {
            isConfirmingDelete = true
            styleButtonAsBadge(sender, titleKey: "confirmDisconnect", color: .systemRed)
            
            // Auto-reset after 5 seconds if no action is taken
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
                guard let self = self, self.isConfirmingDelete else { return }
                self.isConfirmingDelete = false
                self.loadCurrentSettings() 
            }
        } else {
            isConfirmingDelete = false
            _ = ConfigManager.shared.deleteTokenFromKeychain()
            ConfigManager.shared.token = nil
            GitHubAPI.shared.clearRateLimits()
            self.loadCurrentSettings()
            HUDPanel.shared.show(title: Translations.get("configureToken"), subtitle: Translations.get("tokenValidationEmpty"))
            
            if let delegate = NSApp.delegate as? AppDelegate {
                delegate.triggerFullRefresh(nil)
            }
        }
    }
    
    @objc private func toggleLogin(_ sender: NSSwitch) {
        let isEnable = sender.state == .on
        setLoginItemState(enabled: isEnable)
    }
    
    @objc private func toggleOwner(_ sender: NSButton) {
        isUpdatingSelf = true
        ConfigManager.shared.config.showOwner = sender.state == .on
        
        ConfigManager.shared.saveConfig()
        if let delegate = NSApp.delegate as? AppDelegate {
            delegate.rebuildMenu()
        }
        self.isUpdatingSelf = false
    }
    
    @objc private func sortChanged(_ sender: NSSegmentedControl) {
        isUpdatingSelf = true
        let isByName = sender.selectedSegment == 0
        ConfigManager.shared.config.sortBy = isByName ? "name" : "date"
        
        ConfigManager.shared.saveConfig()
        if let delegate = NSApp.delegate as? AppDelegate {
            delegate.rebuildMenu()
        }
        self.isUpdatingSelf = false
    }
    @objc private func indicatorDaysChanged(_ sender: NSStepper) {
        updateIndicatorDaysLabel()
        
        let days = sender.integerValue
        self.isUpdatingSelf = true
        ConfigManager.shared.config.showNewIndicator = (days > 0)
        ConfigManager.shared.config.newIndicatorDays = days
        ConfigManager.shared.saveConfig()
        if let delegate = NSApp.delegate as? AppDelegate {
            delegate.rebuildMenu()
        }
        self.isUpdatingSelf = false
    }
    
    @objc private func layoutChanged(_ sender: NSSegmentedControl) {
        isUpdatingSelf = true
        let layoutModes = ["columns", "cards", "tags"]
        ConfigManager.shared.config.menuLayout = layoutModes[sender.selectedSegment]
        
        ConfigManager.shared.saveConfig()
        if let delegate = NSApp.delegate as? AppDelegate {
            delegate.rebuildMenu()
        }
        self.isUpdatingSelf = false
    }
    
    func changeTextSize(delta: Int) {
        let current = Int(ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize)
        let newValue = max(Int(Constants.menuFontSizeMin), min(Int(Constants.menuFontSizeMax), current + delta))
        guard newValue != current else { return }
        ConfigManager.shared.modifyConfig(persist: false) { $0.menuFontSize = CGFloat(newValue) }
        updateTextSizePicker()
        textSizeSaveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.flushTextSizeChange()
        }
        textSizeSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: workItem)
    }
    
    func updateTextSizePicker() {
        let current = Int(ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize)
        textSizePicker.setValue(current)
        textSizePicker.setEnabled(
            canDecrease: current > Int(Constants.menuFontSizeMin),
            canIncrease: current < Int(Constants.menuFontSizeMax)
        )
    }
    
    func flushTextSizeChange(rebuildMenu: Bool = true) {
        guard let workItem = textSizeSaveWorkItem else { return }
        workItem.cancel()
        textSizeSaveWorkItem = nil
        isUpdatingSelf = true
        defer { isUpdatingSelf = false }
        ConfigManager.shared.saveConfig()
        if rebuildMenu {
            (NSApp.delegate as? AppDelegate)?.rebuildMenu(preserveScroll: true)
        }
    }
    
    private func updateIndicatorDaysLabel() {
        let days = newIndicatorStepper.integerValue
        if days == 0 {
            newIndicatorLabel.stringValue = Translations.get("noNewIndicator").uppercased()
        } else {
            let text = (days == 1) ? Translations.get("indicatorDaySingular") : Translations.get("indicatorDays").format(with: ["days": "\(days)"])
            newIndicatorLabel.stringValue = text.uppercased()
        }
    }
    
    
    private func createBadgeLabel(for textField: NSTextField) -> NSView {
        badgeLabels.append(textField)
        textField.font = .systemFont(ofSize: 10, weight: .bold)
        textField.stringValue = textField.stringValue.uppercased()
        textField.textColor = .secondaryLabelColor
        textField.translatesAutoresizingMaskIntoConstraints = false
        return textField
    }
    
    private func addSettingsRow(to stack: NSStackView, label: NSView, controls: [NSView], subtitle: NSView? = nil, fillsWidth: Bool = false) {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        
        let labelContainer = NSStackView()
        labelContainer.orientation = .vertical
        labelContainer.alignment = .leading
        labelContainer.spacing = 4
        labelContainer.detachesHiddenViews = true
        
        var finalLabel = label
        if let textField = label as? NSTextField {
            textField.lineBreakMode = .byTruncatingTail
            textField.setContentCompressionResistancePriority(NSLayoutConstraint.Priority.defaultLow, for: NSLayoutConstraint.Orientation.horizontal)
            finalLabel = createBadgeLabel(for: textField)
        }
        
        labelContainer.addArrangedSubview(finalLabel)
        if let sub = subtitle {
            labelContainer.addArrangedSubview(sub)
        }
        
        row.addArrangedSubview(labelContainer)
        
        let spring = NSView()
        spring.translatesAutoresizingMaskIntoConstraints = false
        spring.setContentHuggingPriority(NSLayoutConstraint.Priority.defaultLow, for: NSLayoutConstraint.Orientation.horizontal)
        row.addArrangedSubview(spring)
        
        for control in controls {
            control.setContentCompressionResistancePriority(NSLayoutConstraint.Priority.required, for: NSLayoutConstraint.Orientation.horizontal)
            row.addArrangedSubview(control)
        }
        
        stack.addArrangedSubview(row)
        if fillsWidth {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }
    
    private func createInnerStack() -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.detachesHiddenViews = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }
    
    private func styleButtonAsBadge(_ button: NSButton, titleKey: String, color: NSColor? = nil) {
        let title = Translations.get(titleKey).uppercased()
        let attrTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 10 * presentationScale, weight: .bold),
            .foregroundColor: color ?? NSColor.controlTextColor
        ])
        button.attributedTitle = attrTitle
        button.bezelStyle = .rounded
        button.controlSize = badgeControlSize
    }
    
    private func createGroupBox(for innerStack: NSStackView) -> NSBox {
        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = 8
        box.borderWidth = 1
        box.borderColor = NSColor.separatorColor.withAlphaComponent(0.2)
        box.fillColor = NSColor.labelColor.withAlphaComponent(0.04)
        box.titlePosition = .noTitle
        box.translatesAutoresizingMaskIntoConstraints = false
        
        guard let cv = box.contentView else { return box }
        
        innerStack.translatesAutoresizingMaskIntoConstraints = false
        cv.addSubview(innerStack)
        
        let width = box.widthAnchor.constraint(equalToConstant: Self.baseCardWidth)
        cardWidths.append(width)
        sheenCards.append(box)
        NSLayoutConstraint.activate([
            innerStack.topAnchor.constraint(equalTo: cv.topAnchor, constant: 10),
            innerStack.bottomAnchor.constraint(equalTo: cv.bottomAnchor, constant: -10),
            innerStack.leadingAnchor.constraint(equalTo: cv.leadingAnchor, constant: Self.cardInset),
            innerStack.trailingAnchor.constraint(equalTo: cv.trailingAnchor, constant: -Self.cardInset),
            width
        ])
        
        return box
    }
    
    private func isLoginItem() -> Bool {
        let launchAgentPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(Constants.launchAgentLabel).plist")
        return FileManager.default.fileExists(atPath: launchAgentPath.path)
    }
    
    private func setLoginItemState(enabled: Bool) {
        let launchAgentPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(Constants.launchAgentLabel).plist")
        
        if !enabled {
            try? FileManager.default.removeItem(at: launchAgentPath)
        } else {
            let bundlePath = Bundle.main.bundlePath
            let executablePath: String
            
            if bundlePath.hasSuffix(".app") {
                executablePath = Bundle.main.executablePath ?? bundlePath
            } else {
                executablePath = bundlePath
            }
            
            let plistContent = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>\(Constants.launchAgentLabel)</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(executablePath)</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
            </dict>
            </plist>
            """
            
            try? FileManager.default.createDirectory(at: launchAgentPath.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? plistContent.write(to: launchAgentPath, atomically: true, encoding: .utf8)
        }
    }
    
    @objc private func rateLimitUpdated(_ notif: Notification) {
        if let info = notif.object as? RateLimitInfo {
            applyRateLimitToUI(info)
        }
    }
    
    private func updateRateLimitToolTip(force: Bool = false) {
        let token = ConfigManager.shared.token?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasToken = token != nil && !token!.isEmpty
        
        // 1. Immediately apply the lowest/most constrained count observed for the current auth scope
        if let current = GitHubAPI.shared.currentRateLimit {
            if !hasToken || (current.hasToken && current.limit > 60) {
                applyRateLimitToUI(current)
            } else {
                showInitialRateLimitTip(hasToken: hasToken)
            }
        } else {
            showInitialRateLimitTip(hasToken: hasToken)
        }
        
        // Check cooldown and in-flight status unless forced
        if !force {
            if isFetchingRateLimit { return }
            if let lastFetch = lastRateLimitFetchDate, Date().timeIntervalSince(lastFetch) < 3.0 {
                return
            }
        }
        
        // 2. Fetch fresh headers from GitHub in background using /rate_limit endpoint
        // (works without scopes, supports Bearer auth, doesn't consume rate limit quota)
        let endpoint = "\(Constants.githubAPIBaseURL)/rate_limit"
        guard let url = URL(string: endpoint) else { return }
        
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
        if hasToken {
            request.setValue("Bearer \(token!)", forHTTPHeaderField: "Authorization")
        }
        
        isFetchingRateLimit = true
        lastRateLimitFetchDate = Date()
        
        Task {
            defer {
                Task { @MainActor in
                    self.isFetchingRateLimit = false
                }
            }
            do {
                let (_, response) = try await GitHubAPI.shared.session.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse else { return }
                
                await MainActor.run {
                    if httpResponse.statusCode == 200 {
                        GitHubAPI.shared.recordRateLimit(from: httpResponse, wasAuthenticated: hasToken)
                        if let best = GitHubAPI.shared.currentRateLimit {
                            self.applyRateLimitToUI(best)
                        }
                    } else if httpResponse.statusCode == 401 && hasToken {
                        // Token rejected by GitHub
                        let title = Translations.get("rateLimitTitle")
                        let unauth = Translations.get("rateLimitStatusPublic")
                        let tip = "\(title)\n\(unauth)\n\n\(Translations.get("tokenValidationEmpty"))"
                        self.tokenBadge.toolTip = tip
                        self.tokenStatusLabel.toolTip = tip
                    }
                }
            } catch {
                print("Error al consultar el rate limit de GitHub: \(error)")
            }
        }
    }
    
    private func showInitialRateLimitTip(hasToken: Bool) {
        let title = Translations.get("rateLimitTitle")
        let status = Translations.get(hasToken ? "rateLimitStatusAuth" : "rateLimitStatusPublic")
        let tip = hasToken ? "" : Translations.get("rateLimitTip")
        let initialTip = "\(title)\n\(status)\(tip)"
        self.tokenBadge.toolTip = initialTip
        self.tokenStatusLabel.toolTip = initialTip
    }
    
    private func applyRateLimitToUI(_ info: RateLimitInfo) {
        let resetDate = info.resetDate
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        let timeString = formatter.string(from: resetDate)
        
        let minutesRemaining = max(0, Int(resetDate.timeIntervalSinceNow / 60))
        let currentRemaining = info.currentRemaining
        
        let token = ConfigManager.shared.token?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasToken = token != nil && !token!.isEmpty
        
        // Guard against displaying "Conectado" if limit is <= 60
        let isAuth = info.hasToken && (info.limit > 60 || !hasToken)
        let title = Translations.get("rateLimitTitle")
        let status = Translations.get(isAuth ? "rateLimitStatusAuth" : "rateLimitStatusPublic")
        let remainingText = Translations.get("rateLimitRemaining").format(with: ["remaining": "\(currentRemaining)", "limit": "\(info.limit)"])
        let resetText = Translations.get("rateLimitReset").format(with: ["minutes": "\(minutesRemaining)", "time": timeString])
        let tip = isAuth ? "" : Translations.get("rateLimitTip")
        
        let tooltipText = """
        \(title)
        \(status)
        \(remainingText)
        \(resetText)\(tip)
        """
        
        self.tokenBadge.toolTip = tooltipText
        self.tokenStatusLabel.toolTip = tooltipText
    }
    
    override func cancelOperation(_ sender: Any?) {
        if let popover = (NSApp.delegate as? AppDelegate)?.settingsPopover {
            popover.close()
        }
    }
    
    /// Sweeps a liquid-crystal reflection band across the Settings view.
    func sweepSheen(delay: TimeInterval, duration: TimeInterval, startX: CGFloat, endX: CGFloat) {
        view.layoutSubtreeIfNeeded()
        updateSheenMask()
        sheenOverlay.sweep(delay: delay, duration: duration, startX: startX, endX: endX)
    }

    @objc private func updateSheenMask() {
        let path = CGMutablePath()
        for card in sheenCards {
            let frame = sheenOverlay.convert(card.bounds, from: card)
            path.addRoundedRect(in: frame, cornerWidth: card.cornerRadius, cornerHeight: card.cornerRadius)
        }
        let mask = CAShapeLayer()
        mask.path = path
        sheenOverlay.layer?.mask = mask
    }
}

// MARK: - RateLimitBadge
class RateLimitBadge: NSView {
    var onHoverEntered: (() -> Void)?
    private var trackingArea: NSTrackingArea?
    
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = trackingArea { removeTrackingArea(old) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }
    
    override func mouseEntered(with event: NSEvent) {
        onHoverEntered?()
    }
}
