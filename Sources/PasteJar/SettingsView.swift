import AppKit
import Combine
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsModel: ObservableObject {
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var isTrusted = Paster.isTrusted
    @Published var count = 0
    @Published var errorMessage: String?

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

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    @AppStorage(Preferences.Key.pasteOnRelease) private var pasteOnRelease = false
    @AppStorage(Preferences.Key.historyLimit) private var historyLimit = 50
    @AppStorage(Preferences.Key.multiPasteSeparator) private var separator = MultiPasteSeparator.newline
    @AppStorage(Preferences.Key.imageFolder) private var imageFolderPath = Preferences.defaultImageFolder.path
    @AppStorage(Preferences.Key.imageFormat) private var imageFormat = ImageFormat.png

    private var releaseSymbols: String {
        Shortcut.symbols(for: model.shortcut.releaseModifiers)
    }

    private let refresh = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("Generale") {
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
                    if let error = model.shortcutError {
                        Text(error).foregroundStyle(.red)
                    }
                }
            }

            Section("Popup") {
                Toggle(isOn: $pasteOnRelease) {
                    Text("Incolla al rilascio di \(releaseSymbols)")
                    Text("Tieni premuto \(releaseSymbols), scegli con le frecce e rilascia per incollare, come con ⌘Tab. Se è disattivato si incolla con ⏎.")
                }
            }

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
            } header: {
                Text("Cronologia")
            } footer: {
                Text("La cronologia resta solo in memoria e si cancella quando chiudi l'app. Gli elementi fissati (⌘P nel popup) non vengono mai cancellati e restano salvati anche dopo la chiusura.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Incolla multiplo") {
                Picker("Separatore tra gli elementi", selection: $separator) {
                    ForEach(MultiPasteSeparator.allCases) { Text($0.title).tag($0) }
                }
            }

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
            } header: {
                Text("Immagini")
            } footer: {
                Text("Nel popup, con un'immagine selezionata: ⌘S la salva qui, ⇧⌘S ti chiede dove salvarla.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: model.reload)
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

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let makeView: () -> SettingsView

    init(makeView: @escaping () -> SettingsView) {
        self.makeView = makeView
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: makeView()))
            window.title = "Impostazioni PasteJar"
            window.styleMask = [.titled, .closable]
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
