import AppKit
import Combine
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct AppInfo: Identifiable {
    let bundleID: String
    let name: String
    let icon: NSImage?

    var id: String { bundleID }

    init(bundleID: String) {
        self.bundleID = bundleID
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            icon = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            name = bundleID
            icon = nil
        }
    }

    init(running app: NSRunningApplication) {
        bundleID = app.bundleIdentifier ?? ""
        name = app.localizedName ?? bundleID
        icon = app.icon
    }
}

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, history, paste, images, updates

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .history: "History"
        case .paste: "Paste"
        case .images: "Images"
        case .updates: "Updates"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .history: "clock.arrow.circlepath"
        case .paste: "doc.on.clipboard"
        case .images: "photo"
        case .updates: "arrow.down.circle"
        }
    }
}

@MainActor
final class SettingsModel: ObservableObject {
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var isTrusted = Paster.isTrusted
    @Published var count = 0
    @Published var errorMessage: String?
    @Published var pane: SettingsPane? = .general
    @Published private(set) var excludedApps = Preferences.excludedApps.map(AppInfo.init(bundleID:))

    @Published private(set) var shortcut: Shortcut
    @Published private(set) var isRecording = false
    @Published var shortcutError: String?

    let historyCount: () -> Int
    let onClearHistory: () -> Void
    private let hotKeys: HotKeyManager
    private var recordingMonitor: Any?

    init(hotKeys: HotKeyManager, historyCount: @escaping () -> Int, onClearHistory: @escaping () -> Void) {
        self.hotKeys = hotKeys
        self.shortcut = hotKeys.shortcut
        self.historyCount = historyCount
        self.onClearHistory = onClearHistory
    }

    func startRecording() {
        guard !isRecording else { return }
        shortcutError = nil
        isRecording = true
        // Otherwise pressing the current shortcut would open the popup instead of recording it.
        hotKeys.suspend()
        recordingMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.record(event)
            return nil
        }
    }

    func cancelRecording() {
        stopRecording()
        hotKeys.resume()
    }

    func resetShortcut() {
        apply(.defaultValue)
    }

    private func record(_ event: NSEvent) {
        let shortcut = Shortcut(keyCode: Int(event.keyCode), modifiers: event.modifierFlags)
        if shortcut.modifiers.isEmpty, event.keyCode == 53 {
            cancelRecording()
            return
        }
        guard shortcut.isValid else {
            shortcutError = "The shortcut must include ⌘, ⌥ or ⌃."
            return
        }
        stopRecording()
        apply(shortcut)
    }

    private func stopRecording() {
        if let recordingMonitor {
            NSEvent.removeMonitor(recordingMonitor)
            self.recordingMonitor = nil
        }
        isRecording = false
    }

    private func apply(_ newShortcut: Shortcut) {
        if hotKeys.update(to: newShortcut) {
            Preferences.shortcut = newShortcut
            shortcut = newShortcut
            shortcutError = nil
        } else {
            shortcutError = "\(newShortcut.displayString) is already used by another app."
        }
    }

    func reload() {
        isTrusted = Paster.isTrusted
        count = historyCount()
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func clearHistory() {
        onClearHistory()
        count = historyCount()
    }

    func chooseImageFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose the folder where copied images are saved"
        panel.directoryURL = Preferences.imageFolder
        if panel.runModal() == .OK, let url = panel.url {
            Preferences.imageFolder = url
        }
    }

    func revealImageFolder() {
        let folder = Preferences.imageFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    var runningAppsToExclude: [AppInfo] {
        let excluded = Set(Preferences.excludedApps)
        return NSWorkspace.shared.runningApplications
            .filter { app in
                guard app.activationPolicy == .regular, let id = app.bundleIdentifier else { return false }
                return id != Bundle.main.bundleIdentifier && !excluded.contains(id)
            }
            .map(AppInfo.init(running:))
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func exclude(_ bundleIDs: [String]) {
        var current = Preferences.excludedApps
        for id in bundleIDs where !current.contains(id) {
            current.append(id)
        }
        setExcludedApps(current)
    }

    func include(_ bundleID: String) {
        setExcludedApps(Preferences.excludedApps.filter { $0 != bundleID })
    }

    func chooseAppsToExclude() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.prompt = "Exclude"
        panel.message = "Choose the apps whose copies shouldn't be saved"
        if panel.runModal() == .OK {
            exclude(panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
        }
    }

    private func setExcludedApps(_ bundleIDs: [String]) {
        Preferences.excludedApps = bundleIDs
        excludedApps = bundleIDs.map(AppInfo.init(bundleID:))
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

private extension View {
    func settingsPage(_ model: SettingsModel) -> some View {
        formStyle(.grouped)
            .onAppear(perform: model.reload)
    }
}

private struct Footnote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: $model.pane) { pane in
                Label {
                    Text(pane.title)
                } icon: {
                    Image(systemName: pane.symbol)
                }
                .listItemTint(.fixed(.primary))
            }
            .navigationSplitViewColumnWidth(180)
            .toolbar(removing: .sidebarToggle)
            .safeAreaInset(edge: .bottom) { VersionView() }
        } detail: {
            let pane = model.pane ?? .general
            Group {
                switch pane {
                case .general: GeneralSettingsView(model: model)
                case .history: HistorySettingsView(model: model)
                case .paste: PasteSettingsView(model: model)
                case .images: ImageSettingsView(model: model)
                case .updates: UpdatesSettingsView(model: model)
                }
            }
            .navigationTitle(pane.title)
        }
        .frame(width: 700, height: 620)
    }
}

struct GeneralSettingsView: View {
    @ObservedObject var model: SettingsModel

    private let refresh = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                Toggle("Open PasteJar at login", isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
                LabeledContent {
                    HStack {
                        if model.isRecording {
                            Text("Press the new shortcut…")
                                .foregroundStyle(Color.accentColor)
                            Button("Cancel", action: model.cancelRecording)
                        } else {
                            Text(model.shortcut.displayString)
                                .font(.system(.body, design: .rounded).weight(.semibold))
                            Button("Change…", action: model.startRecording)
                            if model.shortcut != .defaultValue {
                                Button("Reset", action: model.resetShortcut)
                            }
                        }
                    }
                } label: {
                    Text("Shortcut")
                    Text(model.shortcutError ?? "Opens the history popup.")
                        .foregroundStyle(model.shortcutError == nil ? Color.secondary : Color.red)
                }
            }

            Section("Permissions") {
                LabeledContent {
                    if model.isTrusted {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Grant…") {
                            Paster.requestTrust()
                            Paster.openAccessibilitySettings()
                        }
                    }
                } label: {
                    Text("Accessibility")
                    Text("Needed to paste automatically into the app you're typing in.")
                }
            }
        }
        .settingsPage(model)
        .onDisappear {
            if model.isRecording { model.cancelRecording() }
        }
        .onReceive(refresh) { _ in model.reload() }
        .alert(
            "Couldn't change the login item",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            presenting: model.errorMessage
        ) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
    }
}

struct HistorySettingsView: View {
    @ObservedObject var model: SettingsModel
    @AppStorage(Preferences.Key.historyLimit) private var historyLimit = 50
    @AppStorage(Preferences.Key.expiryEnabled) private var expiryEnabled = false
    @AppStorage(Preferences.Key.expiryInterval) private var expiryInterval = ExpiryInterval.day
    @AppStorage(Preferences.Key.clearOnLock) private var clearOnLock = false

    private let refresh = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                Picker("Items to keep", selection: $historyLimit) {
                    ForEach(Preferences.historyLimitOptions, id: \.self) { Text("\($0)").tag($0) }
                }
                LabeledContent("Saved items") {
                    HStack {
                        Text("\(model.count)").monospacedDigit()
                        Button("Clear", action: model.clearHistory)
                            .disabled(model.count == 0)
                    }
                }
            } footer: {
                Footnote("The history is kept in memory only and is cleared when the app quits. Pinned items (⌘P in the popup) are never deleted and are kept after the app quits.")
            }

            Section {
                Toggle("Delete old items", isOn: $expiryEnabled)
                Picker("After", selection: $expiryInterval) {
                    ForEach(ExpiryInterval.allCases) { Text($0.title).tag($0) }
                }
                .disabled(!expiryEnabled)
                Toggle("Clear when the Mac is locked", isOn: $clearOnLock)
            } header: {
                Text("Automatic Cleanup")
            } footer: {
                Footnote("An item expires if you don't copy or paste it for the chosen time. Pinned items are never deleted.")
            }

            Section {
                if model.excludedApps.isEmpty {
                    Text("No excluded apps")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.excludedApps) { app in
                    HStack {
                        AppIconView(icon: app.icon)
                        Text(app.name)
                        Spacer()
                        Button {
                            model.include(app.bundleID)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Remove from excluded apps")
                    }
                }
                Menu("Add App…") {
                    ForEach(model.runningAppsToExclude) { app in
                        Button {
                            model.exclude([app.bundleID])
                        } label: {
                            Label {
                                Text(app.name)
                            } icon: {
                                AppIconView(icon: app.icon)
                            }
                        }
                    }
                    Divider()
                    Button("Other App…", action: model.chooseAppsToExclude)
                }
                .fixedSize()
            } header: {
                Text("Excluded Apps")
            } footer: {
                Footnote("Anything you copy while one of these apps is in front isn't saved. Passwords from password managers are always excluded.")
            }
        }
        .settingsPage(model)
        .onReceive(refresh) { _ in model.reload() }
    }
}

struct PasteSettingsView: View {
    @ObservedObject var model: SettingsModel
    @AppStorage(Preferences.Key.pastePlainText) private var pastePlainText = false
    @AppStorage(Preferences.Key.multiPasteSeparator) private var separator = MultiPasteSeparator.newline

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $pastePlainText) {
                    Text("Always paste as plain text")
                    Text(pastePlainText
                        ? "Fonts, colors and links are removed. In the popup, ⇧⏎ pastes with the original formatting."
                        : "In the popup, ⇧⏎ pastes without formatting: no fonts, colors or links.")
                }
            }
            Section {
                Picker("Separator", selection: $separator) {
                    ForEach(MultiPasteSeparator.allCases) { Text($0.title).tag($0) }
                }
            } header: {
                Text("Multiple Items")
            } footer: {
                Footnote("Used between texts when you paste several at once (⇥ or ⇧↑↓ in the popup).")
            }
        }
        .settingsPage(model)
    }
}

struct ImageSettingsView: View {
    @ObservedObject var model: SettingsModel
    @AppStorage(Preferences.Key.imageFolder) private var imageFolderPath = Preferences.defaultImageFolder.path
    @AppStorage(Preferences.Key.imageFormat) private var imageFormat = ImageFormat.png

    var body: some View {
        Form {
            Section {
                LabeledContent("Folder") {
                    HStack {
                        Text((imageFolderPath as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Choose…", action: model.chooseImageFolder)
                        Button {
                            model.revealImageFolder()
                        } label: {
                            Image(systemName: "folder")
                        }
                        .help("Open in Finder")
                    }
                }
                Picker("Format", selection: $imageFormat) {
                    ForEach(ImageFormat.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Footnote("In the popup, with an image selected: ⌘S saves it here, ⇧⌘S asks where to save it.")
            }
        }
        .settingsPage(model)
    }
}

struct UpdatesSettingsView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject private var updates = UpdateChecker.shared
    @AppStorage(Preferences.Key.checkForUpdates) private var checkForUpdates = true

    private var status: String {
        switch updates.state {
        case .idle: "Version \(UpdateChecker.currentVersion)"
        case .checking: "Checking for updates…"
        case .upToDate: "PasteJar \(UpdateChecker.currentVersion) is up to date"
        case .available(let release): "PasteJar \(release.version) is available"
        case .failed: "Couldn't check for updates"
        }
    }

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    HStack {
                        if updates.availableRelease != nil {
                            Button("Download…", action: updates.download)
                        }
                        Button("Check Now") { Task { await updates.check() } }
                            .disabled(updates.state == .checking)
                    }
                } label: {
                    Text(status)
                    if let lastCheck = updates.lastCheck {
                        Text("Last checked \(lastCheck.formatted(.relative(presentation: .named)))")
                    }
                }
                Toggle("Check for updates automatically", isOn: $checkForUpdates)
                    .onChange(of: checkForUpdates) { _, enabled in
                        if enabled { updates.checkIfDue() }
                    }
            } footer: {
                Footnote("PasteJar asks GitHub once a day if there's a new version. Nothing else is sent, least of all your clipboard. New versions are downloaded from the release page and replace the app in your Applications folder.")
            }
        }
        .settingsPage(model)
    }
}

private struct VersionView: View {
    private var version: String {
        "Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")"
    }

    var body: some View {
        Text(version)
            .font(.caption)
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
    }
}

private struct AppIconView: View {
    let icon: NSImage?

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: Self.small(icon))
            } else {
                Image(systemName: "app.dashed")
            }
        }
        .frame(width: 18, height: 18)
    }

    private static func small(_ icon: NSImage) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        return NSImage(size: size, flipped: false) { rect in
            icon.draw(in: rect)
            return true
        }
    }
}

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let makeModel: () -> SettingsModel

    init(makeModel: @escaping () -> SettingsModel) {
        self.makeModel = makeModel
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: makeModel())))
            window.title = "PasteJar Settings"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.toolbar = NSToolbar()
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        // An accessory app isn't brought to the front by the cooperative activation of NSApp.activate().
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}
