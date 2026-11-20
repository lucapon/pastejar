import AppKit

@MainActor
final class HistoryStore {
    private(set) var pinned: [ClipItem] = []
    private(set) var recent: [ClipItem] = []
    var limit: Int {
        didSet { trim() }
    }

    private let storage = PinnedStorage()

    var items: [ClipItem] { pinned + recent }

    init(limit: Int) {
        self.limit = limit
        pinned = storage.load()
    }

    func add(_ item: ClipItem) {
        recent.removeAll { $0.fingerprint == item.fingerprint }
        recent.insert(item, at: 0)
        trim()
    }

    func promote(_ id: UUID) {
        guard let index = recent.firstIndex(where: { $0.id == id }) else { return }
        var item = recent.remove(at: index)
        item.date = Date()
        recent.insert(item, at: 0)
    }

    func remove(_ id: UUID) {
        if let index = pinned.firstIndex(where: { $0.id == id }) {
            pinned.remove(at: index)
            storage.save(pinned)
        }
        recent.removeAll { $0.id == id }
    }

    func clear() {
        recent.removeAll()
    }

    func removeItems(usedBefore cutoff: Date) {
        recent.removeAll { $0.date < cutoff }
    }

    func togglePin(_ id: UUID) {
        if let index = pinned.firstIndex(where: { $0.id == id }) {
            var item = pinned.remove(at: index)
            item.isPinned = false
            recent.removeAll { $0.fingerprint == item.fingerprint }
            let position = recent.firstIndex { $0.date < item.date } ?? recent.endIndex
            recent.insert(item, at: position)
            trim()
        } else if let index = recent.firstIndex(where: { $0.id == id }) {
            var item = recent.remove(at: index)
            item.isPinned = true
            if !pinned.contains(where: { $0.fingerprint == item.fingerprint }) {
                pinned.append(item)
            }
        } else {
            return
        }
        storage.save(pinned)
    }

    private func trim() {
        if recent.count > limit {
            recent.removeLast(recent.count - limit)
        }
    }
}

struct PinnedStorage {
    private struct StoredEntry: Codable {
        let type: String
        let data: Data
    }

    private struct StoredClip: Codable {
        let representations: [[StoredEntry]]
        let sourceAppName: String?
        let sourceBundleID: String?
        let date: Date
    }

    private let url = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("PasteJar/pinned.plist")

    func load() -> [ClipItem] {
        guard let data = try? Data(contentsOf: url),
              let clips = try? PropertyListDecoder().decode([StoredClip].self, from: data)
        else { return [] }
        return clips.compactMap { clip in
            var item = ClipItem.restore(
                representations: clip.representations.map { entries in
                    entries.map { PasteboardEntry(type: NSPasteboard.PasteboardType($0.type), data: $0.data) }
                },
                sourceAppName: clip.sourceAppName,
                sourceBundleID: clip.sourceBundleID,
                date: clip.date
            )
            item?.isPinned = true
            return item
        }
    }

    func save(_ items: [ClipItem]) {
        let clips = items.map { item in
            StoredClip(
                representations: item.representations.map { entries in
                    entries.map { StoredEntry(type: $0.type.rawValue, data: $0.data) }
                },
                sourceAppName: item.sourceAppName,
                sourceBundleID: item.sourceBundleID,
                date: item.date
            )
        }
        do {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let data = try encoder.encode(clips)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("PasteJar: impossibile salvare gli elementi fissati: \(error)")
        }
    }
}

@MainActor
final class ClipboardMonitor {
    var onCapture: ((ClipItem) -> Void)?

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount = -1
    private var timer: Timer?

    func start() {
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    func ignoreCurrentContents() {
        lastChangeCount = pasteboard.changeCount
    }

    private func poll() {
        let changeCount = pasteboard.changeCount
        guard changeCount != lastChangeCount else { return }
        lastChangeCount = changeCount
        guard !Preferences.capturePaused else { return }
        let source = NSWorkspace.shared.frontmostApplication
        if let bundleID = source?.bundleIdentifier, Preferences.excludedApps.contains(bundleID) { return }
        if let item = ClipItem.capture(from: pasteboard, source: source) {
            onCapture?(item)
        }
    }
}
