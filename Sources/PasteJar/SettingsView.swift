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
    case general, history, paste, images

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "Generale"
        case .history: "Cronologia"
        case .paste: "Incolla"
        case .images: "Immagini"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .history: "clock.arrow.circlepath"
        case .paste: "doc.on.clipboard"
        case .images: "photo"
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
        // Altrimenti premere la scorciatoia attuale aprirebbe il popup invece di registrarla.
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
            shortcutError = "La scorciatoia deve contenere almeno ⌘, ⌥ o ⌃."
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
            shortcutError = "\(newShortcut.displayString) è già usata da un'altra app."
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
        panel.prompt = "Scegli"
        panel.message = "Scegli la cartella in cui salvare le immagini copiate"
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
        panel.prompt = "Escludi"
        panel.message = "Scegli le app da cui non salvare ciò che copi"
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
                }
            }
            .navigationTitle(pane.title)
        }
        .frame(width: 700, height: 500)
    }
}

struct GeneralSettingsView: View {
    @ObservedObject var model: SettingsModel

    private let refresh = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                Toggle("Apri PasteJar al login", isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
                LabeledContent {
                    HStack {
                        if model.isRecording {
                            Text("Premi la nuova combinazione…")
                                .foregroundStyle(Color.accentColor)
                            Button("Annulla", action: model.cancelRecording)
                        } else {
                            Text(model.shortcut.displayString)
                                .font(.system(.body, design: .rounded).weight(.semibold))
                            Button("Cambia…", action: model.startRecording)
                            if model.shortcut != .defaultValue {
                                Button("Ripristina", action: model.resetShortcut)
                            }
                        }
                    }
                } label: {
                    Text("Scorciatoia")
                    Text(model.shortcutError ?? "Apre il popup con la cronologia.")
                        .foregroundStyle(model.shortcutError == nil ? Color.secondary : Color.red)
                }
            }

            Section("Permessi") {
                LabeledContent {
                    if model.isTrusted {
                        Label("Concesso", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Concedi…") {
                            Paster.requestTrust()
                            Paster.openAccessibilitySettings()
                        }
                    }
                } label: {
                    Text("Accessibilità")
                    Text("Serve per incollare in automatico nell'app in cui stai scrivendo.")
                }
            }
        }
        .settingsPage(model)
        .onDisappear {
            if model.isRecording { model.cancelRecording() }
        }
        .onReceive(refresh) { _ in model.reload() }
        .alert(
            "Impossibile modificare l'apertura al login",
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
                Picker("Elementi da conservare", selection: $historyLimit) {
                    ForEach(Preferences.historyLimitOptions, id: \.self) { Text("\($0)").tag($0) }
                }
                LabeledContent("Elementi salvati") {
                    HStack {
                        Text("\(model.count)").monospacedDigit()
                        Button("Svuota", action: model.clearHistory)
                            .disabled(model.count == 0)
                    }
                }
            } footer: {
                Footnote("La cronologia resta solo in memoria e si cancella quando chiudi l'app. Gli elementi fissati (⌘P nel popup) non vengono mai cancellati e restano salvati anche dopo la chiusura.")
            }

            Section {
                Toggle("Elimina gli elementi vecchi", isOn: $expiryEnabled)
                Picker("Dopo", selection: $expiryInterval) {
                    ForEach(ExpiryInterval.allCases) { Text($0.title).tag($0) }
                }
                .disabled(!expiryEnabled)
                Toggle("Svuota quando blocchi il Mac", isOn: $clearOnLock)
            } header: {
                Text("Pulizia automatica")
            } footer: {
                Footnote("Un elemento scade se non lo copi né lo incolli per il tempo scelto. Gli elementi fissati non vengono mai eliminati.")
            }

            Section {
                if model.excludedApps.isEmpty {
                    Text("Nessuna app esclusa")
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
                        .help("Togli dalle app escluse")
                    }
                }
                Menu("Aggiungi app…") {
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
                    Button("Altra app…", action: model.chooseAppsToExclude)
                }
                .fixedSize()
            } header: {
                Text("App escluse")
            } footer: {
                Footnote("Ciò che copi mentre una di queste app è in primo piano non viene salvato. Le password dei password manager sono già escluse.")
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
                    Text("Incolla sempre come testo semplice")
                    Text(pastePlainText
                        ? "Font, colori e link vengono rimossi. Nel popup ⇧⏎ incolla con la formattazione originale."
                        : "Nel popup ⇧⏎ incolla senza formattazione: niente font, colori o link.")
                }
            }
            Section {
                Picker("Separatore", selection: $separator) {
                    ForEach(MultiPasteSeparator.allCases) { Text($0.title).tag($0) }
                }
            } header: {
                Text("Incolla multiplo")
            } footer: {
                Footnote("Usato tra i testi quando ne incolli più di uno insieme (⇥ o ⇧↑↓ nel popup).")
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
                LabeledContent("Cartella") {
                    HStack {
                        Text((imageFolderPath as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Scegli…", action: model.chooseImageFolder)
                        Button {
                            model.revealImageFolder()
                        } label: {
                            Image(systemName: "folder")
                        }
                        .help("Apri nel Finder")
                    }
                }
                Picker("Formato", selection: $imageFormat) {
                    ForEach(ImageFormat.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Footnote("Nel popup, con un'immagine selezionata: ⌘S la salva qui, ⇧⌘S ti chiede dove salvarla.")
            }
        }
        .settingsPage(model)
    }
}

private struct VersionView: View {
    private var version: String {
        "Versione \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")"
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
            window.title = "Impostazioni PasteJar"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.toolbar = NSToolbar()
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        // Un'app accessory non viene portata davanti con l'attivazione cooperativa di NSApp.activate().
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}
