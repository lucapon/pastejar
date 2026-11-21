import AppKit

enum MultiPasteSeparator: String, CaseIterable, Identifiable {
    case newline, blankLine, space, none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newline: "New line"
        case .blankLine: "Blank line"
        case .space: "Space"
        case .none: "None"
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

enum ExpiryInterval: Int, CaseIterable, Identifiable {
    case hour = 3600
    case twelveHours = 43_200
    case day = 86_400
    case threeDays = 259_200
    case week = 604_800
    case month = 2_592_000

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .hour: "1 hour"
        case .twelveHours: "12 hours"
        case .day: "1 day"
        case .threeDays: "3 days"
        case .week: "1 week"
        case .month: "30 days"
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
        static let expiryEnabled = "expiryEnabled"
        static let expiryInterval = "expiryInterval"
        static let clearOnLock = "clearOnLock"
        static let checkForUpdates = "checkForUpdates"
    }

    static let defaultImageFolder = FileManager.default
        .urls(for: .picturesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("PasteJar", isDirectory: true)

    static let historyLimitOptions = [20, 50, 100, 200, 500]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.pastePlainText: false,
            Key.historyLimit: 50,
            Key.expiryEnabled: false,
            Key.expiryInterval: ExpiryInterval.day.rawValue,
            Key.clearOnLock: false,
            Key.checkForUpdates: true,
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

    /// Unpinned items last used before this date should be deleted.
    static var expiryCutoff: Date? {
        guard UserDefaults.standard.bool(forKey: Key.expiryEnabled) else { return nil }
        let interval = ExpiryInterval(rawValue: UserDefaults.standard.integer(forKey: Key.expiryInterval)) ?? .day
        return Date().addingTimeInterval(-TimeInterval(interval.rawValue))
    }

    static var clearOnLock: Bool {
        UserDefaults.standard.bool(forKey: Key.clearOnLock)
    }

    static var checkForUpdates: Bool {
        UserDefaults.standard.bool(forKey: Key.checkForUpdates)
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
