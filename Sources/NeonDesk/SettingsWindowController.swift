import AppKit

/// First-launch setup and the Settings window share this form.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController(model: .shared)

    let window: NSWindow
    let nameField = NSTextField()
    let locationField = NSTextField()
    let spotifyBox = NSButton(checkboxWithTitle: "Spotify and lyrics", target: nil, action: nil)
    let reminderBox = NSButton(checkboxWithTitle: "Show my latest Cursor chat title as a reminder", target: nil, action: nil)
    let transitBox = NSButton(checkboxWithTitle: "Show notes from my local transits.json", target: nil, action: nil)
    let saveButton = NSButton(title: "Save", target: nil, action: nil)
    let cancelButton = NSButton(title: "Cancel", target: nil, action: nil)
    let resetButton = NSButton(title: "Reset…", target: nil, action: nil)
    let message = NSTextField(wrappingLabelWithString: "")
    private let heading = NSTextField(labelWithString: "")
    private let model: DeskModel
    private let transport: WeatherService.Transport
    private(set) var firstLaunch = false
    private var loaded = UserSettings.neutral
    private var saveTask: Task<Void, Never>?

    init(model: DeskModel, transport: @escaping WeatherService.Transport = WeatherService.live) {
        self.model = model
        self.transport = transport
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.collectionBehavior = [.moveToActiveSpace]
        // Stay above the companion and lifted widgets.
        window.level = .modalPanel
        build()
    }

    private func note(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.preferredMaxLayoutWidth = 412
        return label
    }

    private func title(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        return label
    }

    private func build() {
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        nameField.placeholderString = UserSettings.defaultName
        nameField.setAccessibilityLabel("Display name")
        locationField.placeholderString = "Off. Enter a city, or latitude, longitude"
        locationField.setAccessibilityLabel("Weather location")
        message.textColor = .systemRed
        message.font = .systemFont(ofSize: 12)
        message.preferredMaxLayoutWidth = 412

        saveButton.target = self
        saveButton.action = #selector(saveClicked)
        saveButton.keyEquivalent = "\r"
        cancelButton.target = self
        cancelButton.action = #selector(cancelClicked)
        cancelButton.keyEquivalent = "\u{1b}"
        resetButton.target = self
        resetButton.action = #selector(resetClicked)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let buttons = NSStackView(views: [resetButton, spacer, cancelButton, saveButton])
        buttons.orientation = .horizontal

        let stack = NSStackView(views: [
            heading,
            note("Everything here is optional and is stored only on this Mac."),
            title("Display name"),
            nameField,
            note("Up to \(DisplayText.nameLimit) characters. Leave blank to show \(UserSettings.defaultName)."),
            title("Weather location"),
            locationField,
            note("Weather stays off while this is blank. When set, the place or coordinates you enter are sent to Open-Meteo."),
            title("Optional features"),
            spotifyBox,
            note("Reads the current Spotify track and looks up lyrics on LRCLIB."),
            reminderBox,
            note("Puts a private chat title on your wallpaper."),
            transitBox,
            note("Reads ~/Library/Application Support/NeonDesk/transits.json. No notes are included."),
            message,
            buttons
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        window.contentView = content
        var constraints = [
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ]
        for view in stack.arrangedSubviews {
            constraints.append(view.widthAnchor.constraint(equalToConstant: 412))
        }
        NSLayoutConstraint.activate(constraints)
        window.initialFirstResponder = nameField
    }

    func prepare(firstLaunch: Bool) {
        self.firstLaunch = firstLaunch
        model.syncSettings()
        loaded = model.settings
        window.title = firstLaunch ? "Welcome to NeonDesk" : "NeonDesk Settings"
        heading.stringValue = firstLaunch ? "Make NeonDesk yours" : "Personalization"
        cancelButton.title = firstLaunch ? "Skip" : "Cancel"
        resetButton.isHidden = firstLaunch
        nameField.stringValue = loaded.displayName ?? ""
        locationField.stringValue = loaded.weatherLocation?.name ?? ""
        spotifyBox.state = loaded.spotifyEnabled ? .on : .off
        reminderBox.state = loaded.cursorReminderEnabled ? .on : .off
        transitBox.state = loaded.transitEnabled ? .on : .off
        message.stringValue = ""
        saveButton.isEnabled = true
    }

    func present(firstLaunch: Bool) {
        Self.installEditMenu()
        if !window.isVisible {
            prepare(firstLaunch: firstLaunch)
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    /// Accessory apps have no main menu, so copy and paste shortcuts need one.
    private static func installEditMenu() {
        guard NSApp.mainMenu == nil else { return }
        let main = NSMenu()
        let holder = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        holder.submenu = edit
        main.addItem(holder)
        NSApp.mainMenu = main
    }

    @objc private func saveClicked() {
        guard saveTask == nil else { return }
        saveTask = Task { @MainActor in
            let saved = await self.save()
            guard !Task.isCancelled else { return }
            self.saveTask = nil
            if saved { self.window.close() }
        }
    }

    /// Validates and stores the form. Returns false and shows a message on failure.
    @MainActor
    func save() async -> Bool {
        message.stringValue = ""
        saveButton.isEnabled = false
        defer { saveButton.isEnabled = true }
        var next = loaded
        do {
            try next.setDisplayName(nameField.stringValue)
        } catch {
            message.stringValue = "Display name: \(error.localizedDescription)"
            return false
        }
        next.spotifyEnabled = spotifyBox.state == .on
        next.cursorReminderEnabled = reminderBox.state == .on
        next.transitEnabled = transitBox.state == .on
        do {
            let place = try DisplayText.validate(locationField.stringValue, limit: DisplayText.locationLimit)
            if place.isEmpty {
                next.weatherLocation = nil
            } else if place != loaded.weatherLocation?.name {
                message.textColor = .secondaryLabelColor
                message.stringValue = "Looking up location…"
                defer { message.textColor = .systemRed }
                next.weatherLocation = try await WeatherService.resolve(place, transport: transport)
                message.stringValue = ""
            }
        } catch {
            message.stringValue = "Weather location: \(error.localizedDescription)"
            return false
        }
        guard !Task.isCancelled else { return false }
        do {
            try model.saveSettings(next)
            firstLaunch = false
            return true
        } catch {
            message.stringValue = "Could not save settings: \(error.localizedDescription)"
            return false
        }
    }

    @objc func cancelClicked() {
        finishWithoutSaving()
        window.close()
    }

    private func finishWithoutSaving() {
        saveTask?.cancel()
        saveTask = nil
        guard firstLaunch else { return }
        firstLaunch = false
        do {
            try model.skipSetup()
        } catch {
            NSLog("NeonDesk: could not record skipped setup: %@", error.localizedDescription)
        }
    }

    func windowWillClose(_ notification: Notification) {
        finishWithoutSaving()
    }

    @objc private func resetClicked() {
        if Self.confirmReset() { window.close() }
    }

    @discardableResult
    static func confirmReset() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Reset personalization?"
        alert.informativeText = "The display name returns to \(UserSettings.defaultName), and weather and optional features turn off. Your theme and companion preferences are kept."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        alert.window.level = NSWindow.Level(rawValue: NSWindow.Level.modalPanel.rawValue + 1)
        guard alert.runModal() == .alertFirstButtonReturn else { return false }
        do {
            try DeskModel.shared.resetSettings()
            shared.firstLaunch = false
            shared.window.close()
            return true
        } catch {
            NSAlert(error: error).runModal()
            return false
        }
    }
}
