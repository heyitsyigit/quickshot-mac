import AppKit

enum ScreenshotStore {
    static func save(png: Data, to folder: URL, format: ImageFormat, date: Date = Date()) throws -> URL {
        let data = try encode(png, as: format)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let name = "Screenshot \(formatter.string(from: date))"

        // Never overwrite a screenshot taken in the same second; add a number instead.
        var url = folder.appendingPathComponent("\(name).\(format.rawValue)")
        var number = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(name) (\(number)).\(format.rawValue)")
            number += 1
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Replaces an already saved screenshot with its edited version, keeping the file's format.
    static func overwrite(_ url: URL, with png: Data) throws {
        try encode(png, as: ImageFormat(rawValue: url.pathExtension) ?? .png).write(to: url, options: .atomic)
    }

    private static func encode(_ png: Data, as format: ImageFormat) throws -> Data {
        switch format {
        case .png:
            return png
        case .jpg:
            guard let jpg = NSBitmapImageRep(data: png)?
                .representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            return jpg
        }
    }
}
