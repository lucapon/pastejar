import AppKit

enum MultiPasteSeparator: String, CaseIterable, Identifiable {
    case newline, blankLine, space, none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newline: "A capo"
        case .blankLine: "Riga vuota"
        case .space: "Spazio"
        case .none: "Nessuno"
        }
    }

    var value: String {
        switch self {
        case .newline: "\n"
        case .blankLine: "\n\n"
        case .space: " "
        case .none: ""
        }
    }
}

enum Preferences {
    enum Key {
        static let pastePlainText = "pastePlainText"
        static let historyLimit = "historyLimit"
        static let multiPasteSeparator = "multiPasteSeparator"
        static let imageFolder = "imageFolder"
        static let imageFormat = "imageFormat"
        static let shortcutKeyCode = "shortcutKeyCode"
        static let shortcutModifiers = "shortcutModifiers"
        static let excludedApps = "excludedApps"
        static let capturePaused = "capturePaused"
    }

    static let defaultImageFolder = FileManager.default
        .urls(for: .picturesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("PasteJar", isDirectory: true)

    static let historyLimitOptions = [20, 50, 100, 200, 500]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.pastePlainText: false,
            Key.historyLimit: 50,
            Key.multiPasteSeparator: MultiPasteSeparator.newline.rawValue,
            Key.imageFolder: defaultImageFolder.path,
            Key.imageFormat: ImageFormat.png.rawValue,
            Key.shortcutKeyCode: Shortcut.defaultValue.keyCode,
            Key.shortcutModifiers: Int(Shortcut.defaultValue.modifiers.rawValue),
        ])
    }

    static var pastePlainText: Bool {
        UserDefaults.standard.bool(forKey: Key.pastePlainText)
    }

    static var historyLimit: Int {
        max(UserDefaults.standard.integer(forKey: Key.historyLimit), 1)
    }

    static var shortcut: Shortcut {
        get {
            let shortcut = Shortcut(
                keyCode: UserDefaults.standard.integer(forKey: Key.shortcutKeyCode),
                modifiers: NSEvent.ModifierFlags(rawValue: UInt(UserDefaults.standard.integer(forKey: Key.shortcutModifiers)))
            )
            return shortcut.isValid ? shortcut : .defaultValue
        }
        set {
            UserDefaults.standard.set(newValue.keyCode, forKey: Key.shortcutKeyCode)
            UserDefaults.standard.set(Int(newValue.modifiers.rawValue), forKey: Key.shortcutModifiers)
        }
    }

    static var imageFolder: URL {
        get {
            UserDefaults.standard.string(forKey: Key.imageFolder)
                .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? defaultImageFolder
        }
        set { UserDefaults.standard.set(newValue.path, forKey: Key.imageFolder) }
    }

    static var imageFormat: ImageFormat {
        UserDefaults.standard.string(forKey: Key.imageFormat).flatMap(ImageFormat.init(rawValue:)) ?? .png
    }

    static var capturePaused: Bool {
        get { UserDefaults.standard.bool(forKey: Key.capturePaused) }
        set { UserDefaults.standard.set(newValue, forKey: Key.capturePaused) }
    }

    static var excludedApps: [String] {
        get { UserDefaults.standard.stringArray(forKey: Key.excludedApps) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: Key.excludedApps) }
    }

    static var multiPasteSeparator: MultiPasteSeparator {
        UserDefaults.standard.string(forKey: Key.multiPasteSeparator)
            .flatMap(MultiPasteSeparator.init(rawValue:)) ?? .newline
    }
}
