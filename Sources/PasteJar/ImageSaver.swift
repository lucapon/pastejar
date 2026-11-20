import AppKit

enum ImageFormat: String, CaseIterable, Identifiable {
    case png, jpeg

    var id: String { rawValue }

    var title: String {
        switch self {
        case .png: "PNG"
        case .jpeg: "JPEG"
        }
    }

    var fileExtension: String {
        switch self {
        case .png: "png"
        case .jpeg: "jpg"
        }
    }

    fileprivate var pasteboardType: NSPasteboard.PasteboardType {
        switch self {
        case .png: .png
        case .jpeg: NSPasteboard.PasteboardType("public.jpeg")
        }
    }

    fileprivate var bitmapType: NSBitmapImageRep.FileType {
        switch self {
        case .png: .png
        case .jpeg: .jpeg
        }
    }
}

enum ImageSaverError: LocalizedError {
    case notAnImage, conversionFailed

    var errorDescription: String? {
        switch self {
        case .notAnImage: "L'elemento selezionato non è un'immagine."
        case .conversionFailed: "Impossibile convertire l'immagine nel formato scelto."
        }
    }
}

enum ImageSaver {
    private static let fileNameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'alle' HH.mm.ss"
        return formatter
    }()

    static func data(for item: ClipItem, format: ImageFormat) throws -> Data {
        guard item.kind == .image else { throw ImageSaverError.notAnImage }
        let entries = item.representations.first ?? []
        if let original = entries.first(where: { $0.type == format.pasteboardType }) {
            return original.data
        }

        let bitmap = entries.lazy.compactMap { NSBitmapImageRep(data: $0.data) }.first
            ?? item.image?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))
        let properties: [NSBitmapImageRep.PropertyKey: Any] = format == .jpeg ? [.compressionFactor: 0.9] : [:]
        guard let data = bitmap?.representation(using: format.bitmapType, properties: properties) else {
            throw ImageSaverError.conversionFailed
        }
        return data
    }

    static func suggestedFileName(for item: ClipItem, format: ImageFormat) -> String {
        "Immagine \(fileNameFormatter.string(from: item.date)).\(format.fileExtension)"
    }

    static func saveToDefaultFolder(_ item: ClipItem) throws -> URL {
        let format = Preferences.imageFormat
        let data = try data(for: item, format: format)
        let folder = Preferences.imageFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = uniqueURL(in: folder, fileName: suggestedFileName(for: item, format: format))
        try data.write(to: url, options: .withoutOverwriting)
        return url
    }

    private static func uniqueURL(in folder: URL, fileName: String) -> URL {
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var url = folder.appendingPathComponent(fileName)
        var counter = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) \(counter).\(ext)")
            counter += 1
        }
        return url
    }
}
