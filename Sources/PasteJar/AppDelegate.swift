import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = HistoryStore(limit: Preferences.historyLimit)
    private let monitor = ClipboardMonitor()
    private lazy var picker = PickerController(store: store)
    private var statusItem: NSStatusItem?
    private var hotKeys: HotKeyManager!
    private var expiryTimer: Timer?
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
            alert.messageText = "Impossibile registrare \(hotKeys.shortcut.displayString)"
            alert.informativeText = "Un'altra app sta già usando questa scorciatoia. Puoi sceglierne un'altra nelle impostazioni."
            alert.runModal()
        }

        setupStatusItem()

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
        } else if items.allSatisfy({ $0.kind == .text }) {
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
            // L'app di destinazione legge gli appunti in modo asincrono: serve una pausa prima di sovrascriverli.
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
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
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

        menu.addItem(NSMenuItem(
            title: "Mostra cronologia (\(hotKeys.shortcut.displayString))",
            action: #selector(showPicker), keyEquivalent: ""
        ))
        menu.addItem(NSMenuItem(
            title: Preferences.capturePaused ? "Riprendi la registrazione" : "Sospendi la registrazione",
            action: #selector(toggleCapture), keyEquivalent: ""
        ))
        menu.addItem(NSMenuItem(title: "Svuota cronologia (\(store.recent.count))", action: #selector(clearHistory), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Impostazioni…", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Esci da PasteJar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) {
            item.target = self
        }
    }

    private static func statusIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let scale: CGFloat = 16 / 636
            let transform = NSAffineTransform()
            transform.translateX(by: 9 - 512 * scale, yBy: 1 - 172 * scale)
            transform.scale(by: scale)
            transform.concat()

            NSColor.black.set()
            NSBezierPath(roundedRect: NSRect(x: 322, y: 712, width: 380, height: 96), xRadius: 30, yRadius: 30).fill()
            let jar = NSBezierPath(roundedRect: NSRect(x: 282, y: 200, width: 460, height: 500), xRadius: 80, yRadius: 80)
            jar.lineWidth = 56
            jar.stroke()
            NSBezierPath(roundedRect: NSRect(x: 372, y: 310, width: 280, height: 280), xRadius: 52, yRadius: 52).fill()

            NSGraphicsContext.current?.compositingOperation = .destinationOut
            let symbol = NSAttributedString(string: "⌘", attributes: [
                .font: NSFont.systemFont(ofSize: 230, weight: .bold),
                .foregroundColor: NSColor.black,
            ])
            let size = symbol.size()
            symbol.draw(at: NSPoint(x: 512 - size.width / 2, y: 448 - size.height / 2))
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

    @objc private func showSettings() {
        DispatchQueue.main.async { self.settings.show() }
    }
}
