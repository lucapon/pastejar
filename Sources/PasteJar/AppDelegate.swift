import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = HistoryStore(limit: Preferences.historyLimit)
    private let monitor = ClipboardMonitor()
    private lazy var picker = PickerController(store: store)
    private var statusItem: NSStatusItem?
    private var hotKeys: HotKeyManager!
    private var expiryTimer: Timer?
    private let updates = UpdateChecker.shared
    private lazy var settings = SettingsWindowController { [unowned self] in
        SettingsModel(
            hotKeys: self.hotKeys,
            historyCount: { [unowned self] in self.store.recent.count },
            onClearHistory: { [unowned self] in self.store.clear() }
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.store.limit != Preferences.historyLimit {
                    self.store.limit = Preferences.historyLimit
                }
                self.removeExpiredItems()
            }
        }

        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                if Preferences.clearOnLock { self?.store.clear() }
            }
        }

        removeExpiredItems()
        expiryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.removeExpiredItems() }
        }

        monitor.onCapture = { [weak self] item in self?.store.add(item) }
        monitor.start()

        picker.onPaste = { [weak self] items, plainText in self?.paste(items, plainText: plainText) }

        hotKeys = HotKeyManager(shortcut: Preferences.shortcut) { [unowned self] in
            self.picker.showOrAdvance()
        }
        if !hotKeys.isRegistered {
            let alert = NSAlert()
            alert.messageText = "Couldn't register \(hotKeys.shortcut.displayString)"
            alert.informativeText = "Another app is already using this shortcut. You can choose a different one in Settings."
            alert.runModal()
        }

        setupStatusItem()
        updates.start()

        if !Paster.isTrusted {
            Paster.requestTrust()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show()
        return false
    }

    private func removeExpiredItems() {
        if let cutoff = Preferences.expiryCutoff {
            store.removeItems(usedBefore: cutoff)
        }
    }

    private func paste(_ items: [ClipItem], plainText: Bool) {
        guard let first = items.first else { return }
        let separator = Preferences.multiPasteSeparator.value
        if items.count == 1 {
            store.promote(first.id)
            runPasteSteps([{ first.write(to: $0, plainText: plainText) }])
        } else if items.allSatisfy({ $0.kind == .text }),
                  plainText || !Paster.isTrusted || !items.contains(where: \.hasFormatting) {
            let text = items.compactMap(\.text).joined(separator: separator)
            runPasteSteps([{ Self.write(text: text, to: $0) }])
        } else if items.allSatisfy({ $0.kind == .files }) {
            let urls = items.flatMap(\.fileURLs)
            runPasteSteps([{ pasteboard in
                pasteboard.clearContents()
                pasteboard.writeObjects(urls as [NSURL])
            }])
        } else if Paster.isTrusted {
            var steps: [(NSPasteboard) -> Void] = []
            for (index, item) in items.enumerated() {
                if index > 0, !separator.isEmpty { steps.append { Self.write(text: separator, to: $0) } }
                steps.append { item.write(to: $0, plainText: plainText) }
            }
            runPasteSteps(steps)
        } else {
            runPasteSteps([{ first.write(to: $0, plainText: plainText) }])
        }
    }

    private func runPasteSteps(_ steps: [(NSPasteboard) -> Void], delay: TimeInterval = 0.06) {
        guard let step = steps.first else { return }
        step(.general)
        monitor.ignoreCurrentContents()

        guard Paster.isTrusted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            Paster.sendPasteShortcut()
            let remaining = Array(steps.dropFirst())
            guard !remaining.isEmpty else { return }
            // The target app reads the clipboard asynchronously, so wait before overwriting it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self.runPasteSteps(remaining, delay: 0)
            }
        }
    }

    private static func write(text: String, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = Self.statusIcon()
        item.button?.setAccessibilityLabel("PasteJar")
        item.button?.appearsDisabled = Preferences.capturePaused
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if let release = updates.availableRelease {
            menu.addItem(NSMenuItem(title: "Download PasteJar \(release.version)…", action: #selector(downloadUpdate), keyEquivalent: ""))
            menu.addItem(.separator())
        }
        menu.addItem(NSMenuItem(
            title: "Show History (\(hotKeys.shortcut.displayString))",
            action: #selector(showPicker), keyEquivalent: ""
        ))
        menu.addItem(NSMenuItem(
            title: Preferences.capturePaused ? "Resume Recording" : "Pause Recording",
            action: #selector(toggleCapture), keyEquivalent: ""
        ))
        menu.addItem(NSMenuItem(title: "Clear History (\(store.recent.count))", action: #selector(clearHistory), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit PasteJar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) {
            item.target = self
        }
    }

    private static func statusIcon() -> NSImage {
        let bounds = KeycapIcon.bounds
        let scale = 14 / bounds.height
        let width = ceil(bounds.width * scale) + 2
        let image = NSImage(size: NSSize(width: width, height: 18), flipped: false) { _ in
            let transform = NSAffineTransform()
            transform.translateX(by: width / 2 - bounds.midX * scale, yBy: 9 - bounds.midY * scale)
            transform.scale(by: scale)
            transform.concat()
            KeycapIcon.draw(ink: .black)
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func showPicker() {
        DispatchQueue.main.async { self.picker.show() }
    }

    @objc private func toggleCapture() {
        Preferences.capturePaused.toggle()
        statusItem?.button?.appearsDisabled = Preferences.capturePaused
    }

    @objc private func clearHistory() {
        store.clear()
    }

    @objc private func downloadUpdate() {
        updates.download()
    }

    @objc private func checkForUpdates() {
        Task {
            let state = await updates.check()
            let alert = NSAlert()
            switch state {
            case .available(let release):
                alert.messageText = "PasteJar \(release.version) is available"
                alert.informativeText = "You have version \(UpdateChecker.currentVersion). Download the new version from GitHub and replace the app in your Applications folder."
                alert.addButton(withTitle: "Download")
                alert.addButton(withTitle: "Later")
            case .upToDate:
                alert.messageText = "PasteJar is up to date"
                alert.informativeText = "Version \(UpdateChecker.currentVersion) is the latest version."
            default:
                alert.messageText = "Couldn't check for updates"
                alert.informativeText = "Check your internet connection and try again."
            }
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn, case .available = state {
                updates.download()
            }
        }
    }

    @objc private func showSettings() {
        DispatchQueue.main.async { self.settings.show() }
    }
}
