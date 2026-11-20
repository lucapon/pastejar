import SwiftUI

struct PickerView: View {
    @ObservedObject var model: PickerModel
    let onPick: (ClipItem) -> Void
    let onSave: (ClipItem, _ askLocation: Bool) -> Void
    let onTogglePin: (ClipItem) -> Void

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            if let current = model.current {
                HStack(spacing: 0) {
                    list.frame(width: 280)
                    Divider()
                    PreviewPane(
                        item: current,
                        onSave: { onSave(current, $0) },
                        onTogglePin: { onTogglePin(current) }
                    )
                    .id(current.id)
                }
            } else if model.query.isEmpty {
                ContentUnavailableView(
                    "Nessun elemento copiato",
                    systemImage: "doc.on.clipboard",
                    description: Text("Copia qualcosa con ⌘C e lo ritroverai qui.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView.search(text: model.query)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            HStack(spacing: 1) {
                if !model.query.isEmpty {
                    Text(model.query)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 2, height: 18)
                if model.query.isEmpty {
                    Text("Scrivi per cercare…")
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 3)
                }
            }
            Spacer()
            if !model.query.isEmpty {
                Text(model.items.count == 1 ? "1 risultato" : "\(model.items.count) risultati")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 15))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        if let header = sectionHeader(at: index) {
                            Text(header)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                                .padding(.top, index == 0 ? 0 : 8)
                                .padding(.bottom, 2)
                        }
                        ClipRow(
                            item: item,
                            index: index,
                            isSelected: index == model.selected,
                            isHovered: model.hoveredID == item.id,
                            markOrder: model.markOrder(of: item.id),
                            onTogglePin: { onTogglePin(item) }
                        )
                        .id(item.id)
                        .onHover { inside in
                            if inside {
                                model.hoveredID = item.id
                            } else if model.hoveredID == item.id {
                                model.hoveredID = nil
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { onPick(item) }
                        .simultaneousGesture(TapGesture().onEnded {
                            model.select(index)
                            if NSEvent.modifierFlags.contains(.command) {
                                model.toggleMark(item.id)
                            }
                        })
                    }
                }
                .padding(8)
            }
            .onChange(of: model.selected) { _, newValue in
                guard model.items.indices.contains(newValue) else { return }
                proxy.scrollTo(model.items[newValue].id)
            }
            .onChange(of: model.session) {
                if let first = model.items.first { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
    }

    private func sectionHeader(at index: Int) -> String? {
        guard model.hasPinnedItems else { return nil }
        let item = model.items[index]
        if index == 0 { return "Fissati" }
        return !item.isPinned && model.items[index - 1].isPinned ? "Recenti" : nil
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if let notice = model.notice {
                Label {
                    Text(notice.text).lineLimit(1).truncationMode(.middle)
                } icon: {
                    Image(systemName: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                }
                .foregroundStyle(notice.isError ? .red : .green)
                if let url = notice.url {
                    Button("Mostra nel Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .controlSize(.small)
                }
            } else if model.canAutoPaste {
                if model.pasteOnRelease {
                    Hint(keys: "rilascia \(model.releaseLabel)", label: "incolla")
                } else {
                    Hint(keys: "⏎", label: "incolla")
                }
                Hint(keys: "⇥ / ⇧↑↓", label: "seleziona più")
                Hint(keys: "⌘P", label: "fissa")
                Hint(keys: "⌘1–9", label: "rapido")
                Hint(keys: "⌘⌫", label: "rimuovi")
                Hint(keys: "esc", label: model.query.isEmpty ? "chiudi" : "annulla ricerca")
            } else {
                Label(
                    "Senza il permesso Accessibilità l'elemento viene solo copiato: poi premi ⌘V",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
            }
            Spacer()
            if !model.marked.isEmpty {
                Text(model.marked.count == 1 ? "1 selezionato" : "\(model.marked.count) selezionati")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.accentColor)
            }
            if !model.items.isEmpty {
                Text("\(model.selected + 1) di \(model.items.count)")
                    .monospacedDigit()
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

private struct Hint: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Text(keys)
                .fontWeight(.semibold)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(.quaternary))
            Text(label)
        }
    }
}

private struct ClipRow: View {
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    let isHovered: Bool
    let markOrder: Int?
    let onTogglePin: () -> Void

    private var showsPin: Bool {
        item.isPinned || isHovered || isSelected
    }

    var body: some View {
        HStack(spacing: 10) {
            ClipThumbnail(item: item)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title.isEmpty ? " " : item.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(item.date, format: .relative(presentation: .named))
                    .font(.caption)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
            }
            Spacer(minLength: 0)
            if let markOrder {
                Text("\(markOrder)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(isSelected ? Color.accentColor : .white)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(Circle().fill(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(Color.accentColor)))
            } else if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.tertiary))
            }
            Button(action: onTogglePin) {
                Image(systemName: item.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: .semibold))
                    .rotationEffect(.degrees(45))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(pinStyle)
            .opacity(showsPin ? 1 : 0)
            .allowsHitTesting(showsPin)
            .help(item.isPinned ? "Sblocca (⌘P)" : "Fissa (⌘P)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(background)
        )
    }
}

extension ClipRow {
    fileprivate var pinStyle: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.white.opacity(item.isPinned ? 1 : 0.8)) }
        return item.isPinned ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)
    }

    fileprivate var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(Color.accentColor) }
        if markOrder != nil { return AnyShapeStyle(Color.accentColor.opacity(0.2)) }
        return AnyShapeStyle(.clear)
    }
}

private struct ClipThumbnail: View {
    let item: ClipItem

    var body: some View {
        switch item.kind {
        case .image:
            if let image = item.image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
        case .files:
            if let icon = item.fileIcon {
                Image(nsImage: icon).resizable().scaledToFit()
            }
        case .text, .other:
            if let icon = item.sourceAppIcon {
                Image(nsImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "doc.text").font(.title3)
            }
        }
    }
}

private struct PreviewPane: View {
    let item: ClipItem
    let onSave: (_ askLocation: Bool) -> Void
    let onTogglePin: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack(spacing: 6) {
                if let icon = item.sourceAppIcon {
                    Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                }
                Text(item.sourceAppName ?? "App sconosciuta")
                Spacer()
                Text(item.details)
                Button(item.isPinned ? "Sblocca ⌘P" : "Fissa ⌘P", action: onTogglePin)
                if item.kind == .image {
                    Button("Salva ⌘S") { onSave(false) }
                    Button("Salva come… ⇧⌘S") { onSave(true) }
                }
            }
            .controlSize(.small)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .text:
            ScrollView {
                Text(item.previewText)
                    .font(.system(size: 13, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(16)
            }
        case .image:
            if let image = item.image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(16)
            }
        case .files:
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(item.fileURLs, id: \.self) { url in
                        HStack(spacing: 10) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable()
                                .frame(width: 32, height: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent)
                                Text(url.deletingLastPathComponent().path)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
        case .other:
            VStack(spacing: 8) {
                Image(systemName: "questionmark.square.dashed").font(.largeTitle)
                Text("Anteprima non disponibile")
            }
            .foregroundStyle(.secondary)
        }
    }
}
