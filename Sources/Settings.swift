import Foundation

enum SettingsKey {
    static let saveToDisk = "saveToDisk"
    static let saveFolder = "saveFolder"
    static let format = "format"
    static let autoCopy = "autoCopy"
    static let afterCapture = "afterCapture"
    static let playSound = "playSound"
}

enum ImageFormat: String, CaseIterable {
    case png, jpg
}

/// How a screenshot is presented after it is taken.
enum AfterCapture: String, CaseIterable {
    case window, thumbnail, hidden

    var title: String {
        switch self {
        case .window: "Open in a window"
        case .thumbnail: "Show thumbnail, click to expand"
        case .hidden: "Do nothing"
        }
    }
}

/// Settings as read at capture time, so changes apply without a relaunch.
struct Settings {
    static let defaultFolder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Pictures/Screenshots").path

    static func registerDefaults(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            SettingsKey.saveToDisk: true,
            SettingsKey.saveFolder: defaultFolder,
            SettingsKey.format: ImageFormat.png.rawValue,
            SettingsKey.autoCopy: true,
            SettingsKey.afterCapture: AfterCapture.window.rawValue,
            SettingsKey.playSound: true,
        ])
    }

    let saveToDisk: Bool
    let folder: URL
    let format: ImageFormat
    let autoCopy: Bool
    let afterCapture: AfterCapture
    let playSound: Bool

    init(_ defaults: UserDefaults = .standard) {
        saveToDisk = defaults.bool(forKey: SettingsKey.saveToDisk)
        folder = URL(fileURLWithPath: defaults.string(forKey: SettingsKey.saveFolder) ?? Self.defaultFolder,
                     isDirectory: true)
        format = ImageFormat(rawValue: defaults.string(forKey: SettingsKey.format) ?? "") ?? .png
        autoCopy = defaults.bool(forKey: SettingsKey.autoCopy)
        afterCapture = AfterCapture(rawValue: defaults.string(forKey: SettingsKey.afterCapture) ?? "") ?? .window
        playSound = defaults.bool(forKey: SettingsKey.playSound)
    }
}
