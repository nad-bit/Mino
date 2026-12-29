import Cocoa
import QuartzCore

class AddRepoViewController: NSViewController, NSTextFieldDelegate, NSWindowDelegate {
    private var inputField: NSTextField!
    private let eyeButton = AddRepoEyeButton(frame: .zero)
    private var clipboardTimer: Timer?
    private var okButton: NSButton!
    private var closeWorkItem: DispatchWorkItem?
    private var errorTintReset: DispatchWorkItem?
    
    // Callback to pass data back to AppDelegate/Coordinator
    var completionHandler: ((String?, String?, String?, @escaping (Bool) -> Void) -> Void)?
    
    override func loadView() {
        // Use a plain NSView as root — the NSPopover container provides the native
        // translucent material automatically, matching Preferences and Notes windows.
        let rootView = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 145))
        self.view = rootView
        
        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .centerX
        mainStack.spacing = 14
        mainStack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        rootView.addSubview(mainStack)
        
        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: rootView.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
            
            rootView.widthAnchor.constraint(equalToConstant: 240),
            rootView.heightAnchor.constraint(equalToConstant: 145)
        ])
        
        eyeButton.translatesAutoresizingMaskIntoConstraints = false
        eyeButton.target = self
        eyeButton.action = #selector(eyeClicked)
        mainStack.addArrangedSubview(eyeButton)
        
        // Input Area - Focused, single-line, efficient
        inputField = NSTextField()
        inputField.placeholderString = Translations.get("repoPlaceholder")
        inputField.font = .systemFont(ofSize: 13, weight: .medium)
        inputField.alignment = .center
        inputField.isBezeled = false
        inputField.drawsBackground = false
        inputField.focusRingType = .none
        inputField.translatesAutoresizingMaskIntoConstraints = false
        inputField.delegate = self
        inputField.usesSingleLineMode = true
        inputField.cell?.wraps = false
        inputField.cell?.isScrollable = true
        mainStack.addArrangedSubview(inputField)
        
        // Subtle Separator / Underline for the input
        let underline = NSView()
        underline.wantsLayer = true
        underline.layer?.backgroundColor = NSColor.separatorColor.cgColor
        underline.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(underline)
        
        okButton = NSButton(title: Translations.get("add").uppercased(), target: self, action: #selector(okClicked))
        okButton.keyEquivalent = "\r"
        okButton.bezelStyle = .rounded
        okButton.translatesAutoresizingMaskIntoConstraints = false
        okButton.controlSize = .small
        
        // Style the button as a premium badge
        let attrTitle = NSAttributedString(string: Translations.get("add").uppercased(), attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .bold),
            .foregroundColor: NSColor.controlTextColor
        ])
        okButton.attributedTitle = attrTitle
        
        mainStack.addArrangedSubview(okButton)
        
        NSLayoutConstraint.activate([
            eyeButton.widthAnchor.constraint(equalToConstant: 60),
            eyeButton.heightAnchor.constraint(equalToConstant: 40),
            inputField.widthAnchor.constraint(equalTo: mainStack.widthAnchor, constant: -20),
            underline.heightAnchor.constraint(equalToConstant: 1),
            underline.widthAnchor.constraint(equalTo: inputField.widthAnchor, multiplier: 0.8),
            okButton.widthAnchor.constraint(equalToConstant: 80),
            okButton.heightAnchor.constraint(equalToConstant: 24)
        ])
    }
    
    override func viewWillAppear() {
        super.viewWillAppear()
        resetAndPrepare()
        self.preferredContentSize = NSSize(width: 240, height: 145)
    }
    
    override func viewDidAppear() {
        super.viewDidAppear()
        // Ensure focus and scroll reset are applied after the window is fully on screen
        if let window = view.window {
            window.delegate = self
            focusInput()
            eyeButton.startFollowingPointer(in: view)
        }
    }
    
    override func viewWillDisappear() {
        super.viewWillDisappear()
        clipboardTimer?.invalidate()
        clipboardTimer = nil
        closeWorkItem?.cancel()
        closeWorkItem = nil
        errorTintReset?.cancel()
        errorTintReset = nil
        eyeButton.stopFollowingPointer()
        eyeButton.layer?.removeAllAnimations()
    }
    
    private func resetAndPrepare() {
        eyeButton.resetAppearance()
        
        checkClipboardForRepo()
        
        clipboardTimer?.invalidate()
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            if self?.view.window?.isVisible == true {
                self?.checkClipboardForRepo()
            }
        }
        
        focusInput()
    }

    func focusInput() {
        view.window?.makeFirstResponder(inputField)
    }
    
    @objc private func eyeClicked() {
        guard closeWorkItem == nil else { return }
        errorTintReset?.cancel()
        errorTintReset = nil
        eyeButton.layer?.removeAllAnimations()
        eyeButton.showCloseFeedback()
        
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
            shake.timingFunction = CAMediaTimingFunction(name: .linear)
            shake.duration = 0.4
            shake.values = [-6.0, 6.0, -5.0, 5.0, -4.0, 4.0, -2.0, 2.0, 0.0]
            eyeButton.layer?.add(shake, forKey: "shakeNode")
        }
        
        let close = DispatchWorkItem { [weak self] in
            guard let self, let popover = (NSApp.delegate as? AppDelegate)?.addRepoPopover,
                  popover.contentViewController === self else { return }
            popover.close()
        }
        closeWorkItem = close
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: close)
    }
    
    private func checkClipboardForRepo() {
        // Only auto-fill if the field is empty to avoid fighting with manual typing
        guard inputField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        if let clipboardRepo = Utils.getGitHubRepoFromClipboard() {
            if !ConfigManager.shared.config.repos.contains(where: { $0.name.lowercased() == clipboardRepo.lowercased() }) {
                inputField.stringValue = clipboardRepo
            }
        }
    }
    
    @objc func okClicked() {
        guard okButton.isEnabled else { return }
        let text = inputField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        
        okButton.isEnabled = false
        let handler: (Bool) -> Void = { [weak self] success in
            guard let self = self else { return }
            self.okButton.isEnabled = true
            if success {
                self.inputField.stringValue = ""
                if self.closeWorkItem == nil { self.playSuccessAnimation() }
            } else if self.closeWorkItem == nil {
                self.playErrorAnimation()
            }
        }
        
        // Pass everything as manual, RepoCoordinator.addRepoSmart will distinguish 
        // between GitHub (owner/repo) and Cask (name) automatically.
        completionHandler?(text, "manual", nil, handler)
    }
    
    private func playSuccessAnimation() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let bounce = CAKeyframeAnimation(keyPath: "transform.translation.y")
        bounce.values = [0, 6.0, -3.0, 2.0, 0]
        bounce.keyTimes = [0.0, 0.25, 0.5, 0.75, 1.0]
        bounce.duration = 0.4
        bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        eyeButton.layer?.add(bounce, forKey: "successBounce")
    }
    
    // MARK: - NSTextFieldDelegate
    
    func controlTextDidChange(_ obj: Notification) {
        if inputField.stringValue.isEmpty {
            inputField.currentEditor()?.selectedRange = NSRange(location: 0, length: 0)
        }
    }
    
    private func playErrorAnimation() {
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
            shake.duration = 0.4
            shake.values = [-4.0, 4.0, -3.0, 3.0, 0.0]
            eyeButton.layer?.add(shake, forKey: "errorShake")
        }
        eyeButton.eyeColor = .systemRed
        errorTintReset?.cancel()
        let reset = DispatchWorkItem { [weak self] in
            self?.eyeButton.eyeColor = Utils.appIconColor
            self?.errorTintReset = nil
        }
        errorTintReset = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: reset)
    }
    
    override func cancelOperation(_ sender: Any?) {
        if let popover = (NSApp.delegate as? AppDelegate)?.addRepoPopover {
            popover.close()
        }
    }
    
}
