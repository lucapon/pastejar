import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class PickerModel: ObservableObject {
    @Published private(set) var items: [ClipItem] = []
    @Published var selected = 0
    @Published var session = 0
    @Published var canAutoPaste = true
    @Published var pasteOnRelease = false
    @Published var releaseLabel = "⌘"
    @Published var marked: [UUID] = []
    @Published var notice: Notice?
    @Published var hoveredID: UUID?
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            refilter()
            select(query.isEmpty ? initialSelection : 0)
        }
    }

    struct Notice: Equatable {
        let text: String
        var url: URL?
        var isError = false
    }

    private var allItems: [ClipItem] = []
    private var rangeAnchor: Int?
    private var marksBeforeRange: [UUID] = []

    var current: ClipItem? {
        items.indices.contains(selected) ? items[selected] : nil
    }

    var hasPinnedItems: Bool {
        items.first?.isPinned == true
    }

    var itemsToPaste: [ClipItem] {
        if marked.isEmpty { return current.map { [$0] } ?? [] }
        return marked.compactMap { id in allItems.first { $0.id == id } }
    }

    /// Il popup si apre sull'ultimo elemento copiato, non sui fissati.
    private var initialSelection: Int {
        items.firstIndex { !$0.isPinned } ?? 0
    }

    func markOrder(of id: UUID) -> Int? {
        marked.firstIndex(of: id).map { $0 + 1 }
    }

    func select(_ index: Int) {
        endRange()
        selected = min(max(index, 0), max(items.count - 1, 0))
    }

    func reset(items newItems: [ClipItem]) {
        allItems = newItems
        query = ""
        refilter()
        select(initialSelection)
        marked = []
        notice = nil
    }

    func update(items newItems: [ClipItem], keeping id: UUID?) {
        allItems = newItems
        refilter()
        marked.removeAll { marked in !newItems.contains { $0.id == marked } }
        select(id.flatMap { id in items.firstIndex { $0.id == id } } ?? selected)
    }

    func extendSelection(by delta: Int) {
        guard !items.isEmpty else { return }
        if rangeAnchor == nil {
            rangeAnchor = selected
            marksBeforeRange = marked
        }
        let anchor = rangeAnchor ?? selected
        selected = min(max(selected + delta, 0), items.count - 1)
        let range = anchor <= selected ? Array(anchor...selected) : Array((selected...anchor).reversed())
        let rangeIDs = range.map { items[$0].id }
        marked = marksBeforeRange.filter { !rangeIDs.contains($0) } + rangeIDs
    }

    func endRange() {
        rangeAnchor = nil
    }

    func toggleMark(_ id: UUID) {
        endRange()
        if let index = marked.firstIndex(of: id) {
            marked.remove(at: index)
        } else {
            marked.append(id)
        }
    }

    func toggleMarkAll() {
        endRange()
        let visible = items.map(\.id)
        marked = visible.allSatisfy(marked.contains) ? [] : visible
    }

    private func refilter() {
        let query = query.trimmingCharacters(in: .whitespaces)
        items = query.isEmpty ? allItems : allItems.filter { $0.matches(query) }
    }
}

final class PickerPanel: NSPanel {
    var onResignKey: (() -> Void)?

    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }
}

@MainActor
final class PickerController {
    var onPaste: (([ClipItem]) -> Void)?

    private let store: HistoryStore
    private let model = PickerModel()
    private let panel = PickerPanel(size: NSSize(width: 800, height: 480))
    private var keyMonitor: Any?
    private var shiftHeldSinceOpen = false
    private var releaseModifiers: NSEvent.ModifierFlags = [.command]

    private static let digitKeyCodes: [UInt16: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9,
    ]

    init(store: HistoryStore) {
        self.store = store

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.maskImage = Self.roundedMask(radius: 14)

        let host = NSHostingView(rootView: PickerView(
            model: model,
            onPick: { [weak self] item in self?.paste([item]) },
            onSave: { [weak self] item, askLocation in self?.save(item, askLocation: askLocation) },
            onTogglePin: { [weak self] item in self?.togglePin(item) }
        ))
        host.sizingOptions = []
        host.frame = background.bounds
        host.autoresizingMask = [.width, .height]
        background.addSubview(host)

        panel.contentView = background
        panel.onResignKey = { [weak self] in self?.hide() }
    }

    func showOrAdvance(pasteOnRelease: Bool, releaseModifiers: NSEvent.ModifierFlags) {
        if panel.isVisible {
            move(by: 1)
        } else {
            show(pasteOnRelease: pasteOnRelease, releaseModifiers: releaseModifiers)
        }
    }

    func show(pasteOnRelease: Bool = false, releaseModifiers: NSEvent.ModifierFlags = []) {
        model.reset(items: store.items)
        model.session += 1
        model.canAutoPaste = Paster.isTrusted
        model.pasteOnRelease = pasteOnRelease && !releaseModifiers.isEmpty
        model.releaseLabel = Shortcut.symbols(for: releaseModifiers)
        self.releaseModifiers = releaseModifiers
        shiftHeldSinceOpen = NSEvent.modifierFlags.contains(.shift)

        center(on: Self.screenUnderMouse())
        panel.makeKeyAndOrderFront(nil)

        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
                guard let self, self.panel.isKeyWindow else { return event }
                if event.type == .flagsChanged {
                    self.handleFlagsChanged(event.modifierFlags)
                    return event
                }
                self.handle(event)
                return nil
            }
        }

        // I modificatori possono essere già stati rilasciati prima che il pannello diventasse key.
        if model.pasteOnRelease {
            handleFlagsChanged(NSEvent.modifierFlags)
        }
    }

    func hide() {
        model.pasteOnRelease = false
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(Shortcut.relevantModifiers)
        let command = flags.contains(.command)

        switch Int(event.keyCode) {
        case kVK_DownArrow, kVK_RightArrow:
            extendsSelection(event) ? model.extendSelection(by: 1) : move(by: 1)
        case kVK_UpArrow, kVK_LeftArrow:
            extendsSelection(event) ? model.extendSelection(by: -1) : move(by: -1)
        case kVK_PageDown: move(by: 5, wrap: false)
        case kVK_PageUp: move(by: -5, wrap: false)
        case kVK_Home: model.select(0)
        case kVK_End: model.select(model.items.count - 1)
        case kVK_Return, kVK_ANSI_KeypadEnter: pasteSelected()
        case kVK_Tab: if let item = model.current { model.toggleMark(item.id) }
        case kVK_Escape:
            if model.query.isEmpty { hide() } else { model.query = "" }
        case kVK_ForwardDelete: removeSelected()
        case kVK_Delete where command: removeSelected()
        case kVK_Delete where flags.contains(.option): deleteLastQueryWord()
        case kVK_Delete: if !model.query.isEmpty { model.query.removeLast() }
        case kVK_ANSI_S where command:
            if let item = model.current { save(item, askLocation: extendsSelection(event)) }
        case kVK_ANSI_P where command: if let item = model.current { togglePin(item) }
        case kVK_ANSI_A where command: model.toggleMarkAll()
        case kVK_ANSI_V where command: pasteSelected()
        default:
            if command {
                if let number = Self.digitKeyCodes[event.keyCode], number <= model.items.count {
                    paste([model.items[number - 1]])
                }
            } else if !flags.contains(.control), let characters = event.characters, Self.isPrintable(characters) {
                model.query += characters
            }
        }
    }

    private static func isPrintable(_ characters: String) -> Bool {
        !characters.isEmpty && characters.unicodeScalars.allSatisfy { scalar in
            !CharacterSet.controlCharacters.contains(scalar) && !(0xF700...0xF8FF).contains(scalar.value)
        }
    }

    private func deleteLastQueryWord() {
        var query = model.query
        while query.last == " " { query.removeLast() }
        while let last = query.last, last != " " { query.removeLast() }
        model.query = query
    }

    // Lo Shift ancora premuto dalla scorciatoia di apertura non conta come modificatore (né per ⇧↑↓ né per ⇧⌘S).
    private func extendsSelection(_ event: NSEvent) -> Bool {
        event.modifierFlags.contains(.shift) && !shiftHeldSinceOpen
    }

    private func handleFlagsChanged(_ flags: NSEvent.ModifierFlags) {
        if !flags.contains(.shift) {
            shiftHeldSinceOpen = false
        }
        guard model.pasteOnRelease, flags.intersection(releaseModifiers).isEmpty else { return }
        if model.current != nil {
            pasteSelected()
        } else {
            hide()
        }
    }

    private func move(by delta: Int, wrap: Bool = true) {
        let count = model.items.count
        guard count > 0 else { return }
        let target = model.selected + delta
        model.endRange()
        model.selected = wrap ? ((target % count) + count) % count : min(max(target, 0), count - 1)
    }

    private func pasteSelected() {
        let items = model.itemsToPaste
        if !items.isEmpty { paste(items) }
    }

    private func paste(_ items: [ClipItem]) {
        hide()
        onPaste?(items)
    }

    private func save(_ item: ClipItem, askLocation: Bool) {
        guard item.kind == .image else {
            NSSound.beep()
            return
        }
        if askLocation {
            saveAs(item)
            return
        }
        do {
            let url = try ImageSaver.saveToDefaultFolder(item)
            // Dopo un salvataggio rilasciare i modificatori non deve anche incollare.
            model.pasteOnRelease = false
            showNotice(.init(text: "Salvata in \((url.path as NSString).abbreviatingWithTildeInPath)", url: url))
        } catch {
            showNotice(.init(text: error.localizedDescription, isError: true))
        }
    }

    private func saveAs(_ item: ClipItem) {
        let format = Preferences.imageFormat
        let data: Data
        do {
            data = try ImageSaver.data(for: item, format: format)
        } catch {
            showNotice(.init(text: error.localizedDescription, isError: true))
            return
        }

        let previousApp = NSWorkspace.shared.frontmostApplication
        hide()

        let folder = Preferences.imageFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let panel = NSSavePanel()
        panel.directoryURL = folder
        panel.nameFieldStringValue = ImageSaver.suggestedFileName(for: item, format: format)
        panel.allowedContentTypes = [format == .png ? .png : .jpeg]
        panel.canCreateDirectories = true

        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
        previousApp?.activate()
    }

    private func showNotice(_ notice: PickerModel.Notice) {
        model.notice = notice
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            if self?.model.notice == notice { self?.model.notice = nil }
        }
    }

    private func removeSelected() {
        guard let item = model.current else { return }
        store.remove(item.id)
        model.update(items: store.items, keeping: nil)
    }

    private func togglePin(_ item: ClipItem) {
        store.togglePin(item.id)
        model.update(items: store.items, keeping: item.id)
    }

    private func center(on screen: NSScreen?) {
        guard let frame = screen?.visibleFrame else {
            panel.center()
            return
        }
        let size = panel.frame.size
        let origin = NSPoint(
            x: frame.midX - size.width / 2,
            y: frame.midY - size.height / 2 + frame.height * 0.08
        )
        panel.setFrameOrigin(origin)
    }

    private static func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
