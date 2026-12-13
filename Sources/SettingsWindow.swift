import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.saveToDisk) private var saveToDisk = true
    @AppStorage(SettingsKey.saveFolder) private var saveFolder = Settings.defaultFolder
    @AppStorage(SettingsKey.format) private var format = ImageFormat.png.rawValue
    @AppStorage(SettingsKey.autoCopy) private var autoCopy = true
    @AppStorage(SettingsKey.afterCapture) private var afterCapture = AfterCapture.window
    @AppStorage(SettingsKey.playSound) private var playSound = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginMessage: String?

    var body: some View {
        Form {
            Section("Saving") {
                Toggle("Save screenshots to disk", isOn: $saveToDisk)
                LabeledContent("Folder") {
                    Text((saveFolder as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1).truncationMode(.middle).help(saveFolder)
                    Button("Choose…", action: chooseFolder)
                }
                .disabled(!saveToDisk)
                Picker("File format", selection: $format) {
                    ForEach(ImageFormat.allCases, id: \.rawValue) { Text($0.rawValue.uppercased()).tag($0.rawValue) }
                }
                .disabled(!saveToDisk)
            }
            Section("Capture") {
                LabeledContent("Shortcut", value: "⌘⇧2")
                Picker("After capture", selection: $afterCapture) {
                    ForEach(AfterCapture.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Copy to clipboard automatically", isOn: $autoCopy)
                if !autoCopy && !saveToDisk && afterCapture != .window {
                    Text("Copying and saving are both off: \(afterCapture == .hidden ? "screenshots will be lost." : "a screenshot is lost unless you click its thumbnail.")")
                        .font(.callout).foregroundStyle(.orange)
                }
                Toggle("Play sound", isOn: $playSound)
            }
            Section("General") {
                Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                if let loginMessage {
                    Text(loginMessage).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.directoryURL = URL(fileURLWithPath: saveFolder)
        if panel.runModal() == .OK, let url = panel.url { saveFolder = url.path }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        loginMessage = nil
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            loginMessage = "Could not change this setting: \(error.localizedDescription)"
        }
        let status = SMAppService.mainApp.status
        if status == .requiresApproval {
            loginMessage = "Approve it in System Settings > General > Login Items."
        }
        launchAtLogin = status == .enabled
    }
}

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    var onClose: (() -> Void)?

    init() {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
        window.title = "Settings"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func present() {
        if let window, !window.isVisible {
            // SwiftUI applies its size late, so set it ourselves before centering.
            if let view = window.contentView { window.setContentSize(view.fittingSize) }
            window.center()
        }
        window?.presentInFront()
    }

    func windowDidBecomeKey(_ notification: Notification) { window?.settleLevel() }
    func windowWillClose(_ notification: Notification) { onClose?() }
}
