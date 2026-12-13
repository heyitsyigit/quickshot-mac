import AppKit
import Carbon.HIToolbox

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private lazy var preview: PreviewWindowController = {
        let controller = PreviewWindowController()
        controller.onClose = { [weak self] in self?.returnFocusIfIdle() }
        return controller
    }()
    private var thumbnail: ThumbnailPanel?
    private lazy var settingsWindow: SettingsWindowController = {
        let controller = SettingsWindowController()
        controller.onClose = { [weak self] in self?.returnFocusIfIdle() }
        return controller
    }()
    private var isCapturing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.registerDefaults()
        NSApp.mainMenu = makeMainMenu()

        // To change the shortcut, edit this, the menu item's keyEquivalent and SettingsView.
        hotKey = HotKey(keyCode: kVK_ANSI_2, modifiers: cmdKey | shiftKey) { [weak self] in
            MainActor.assumeIsolated { self?.capture() }
        }

        NSLog("Hotkey ⌘⇧2: %@", hotKey != nil ? "registered" : "registration failed")

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder",
                                           accessibilityDescription: "Quickshot")

        let menu = NSMenu()
        let item = menu.addItem(withTitle: "Take Screenshot", action: #selector(capture), keyEquivalent: "")
        item.target = self
        if hotKey != nil {
            item.keyEquivalent = "2"
            item.keyEquivalentModifierMask = [.command, .shift]
        } else {
            menu.addItem(withTitle: "⌘⇧2 is unavailable", action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    /// Never visible in the menu bar, but makes shortcuts such as ⌘W, ⌘C and ⌘, work in our windows.
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let menu = NSMenu(title: title)
            main.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
            return menu
        }
        let app = submenu("Quickshot")
        app.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        app.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = submenu("Edit")
        edit.addItem(withTitle: "Undo", action: #selector(PreviewWindowController.undoStroke(_:)), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: #selector(PreviewWindowController.redoStroke(_:)), keyEquivalent: "Z")
        edit.addItem(withTitle: "Copy", action: #selector(PreviewWindowController.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Pen", action: #selector(PreviewWindowController.togglePen(_:)), keyEquivalent: "p")
            .keyEquivalentModifierMask = []

        let view = submenu("View")
        view.addItem(withTitle: "Zoom In", action: #selector(PreviewWindowController.zoomIn(_:)), keyEquivalent: "+")
        view.addItem(withTitle: "Zoom Out", action: #selector(PreviewWindowController.zoomOut(_:)), keyEquivalent: "-")
        view.addItem(withTitle: "Zoom to Fit", action: #selector(PreviewWindowController.zoomToFit(_:)), keyEquivalent: "0")

        let window = submenu("Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        return main
    }

    @objc private func openSettings() { settingsWindow.present() }

    /// Gives focus back to the previous app once the last window closes, so ⌘V goes straight there.
    private func returnFocusIfIdle() {
        DispatchQueue.main.async {
            let hasWindow = NSApp.windows.contains { $0.styleMask.contains(.titled) && ($0.isVisible || $0.isMiniaturized) }
            if !hasWindow && !self.isCapturing { NSApp.hide(nil) }
        }
    }

    @objc private func capture() {
        guard !isCapturing else { return }
        guard ensureScreenAccess() else { return }

        // Keep the old preview out of the shot; it comes back if the capture is cancelled.
        let previewWasVisible = preview.window?.isVisible == true
        preview.commitEdits()
        preview.window?.orderOut(nil)
        let thumbnailWasVisible = thumbnail?.isVisible == true
        thumbnail?.hideNow()
        let restore = { [self] in
            if previewWasVisible { preview.present() }
            if thumbnailWasVisible { thumbnail?.show() }
        }
        let settings = Settings()

        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("quickshot-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = (settings.playSound ? ["-i"] : ["-i", "-x"]) + [file.path]
        process.terminationHandler = { _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(file, settings: settings, onCancel: restore) }
            }
        }
        do {
            try process.run()
            isCapturing = true
        } catch {
            restore()
            showError("Could not start the screenshot tool: \(error.localizedDescription)")
        }
    }

    private func ensureScreenAccess() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }

        // macOS shows its own permission prompt only once; after that we guide the user.
        let askedKey = "didRequestScreenAccess"
        if !UserDefaults.standard.bool(forKey: askedKey) {
            UserDefaults.standard.set(true, forKey: askedKey)
            return CGRequestScreenCaptureAccess()
        }

        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Screen Recording permission needed"
        alert.informativeText = "Allow Quickshot under Screen Recording in Privacy & Security settings, then quit and reopen the app."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        return false
    }

    func finish(_ file: URL, settings: Settings, onCancel: () -> Void) {
        isCapturing = false
        defer { try? FileManager.default.removeItem(at: file) }

        // Cancelling with Esc creates no file; the clipboard is left alone.
        guard let png = try? Data(contentsOf: file), let image = NSImage(data: png) else {
            onCancel()
            return
        }

        // Clipboard first: the image survives even if saving fails.
        let copied = settings.autoCopy && Clipboard.copy(png: png)

        var savedURL: URL?
        var saveError: Error?
        if settings.saveToDisk {
            do {
                savedURL = try ScreenshotStore.save(png: png, to: settings.folder, format: settings.format)
            } catch {
                saveError = error
            }
        }

        thumbnail = nil
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            switch settings.afterCapture {
            case .window:
                preview.show(image: image, png: png, fileURL: savedURL, copied: copied, on: screen)
            case .thumbnail:
                let panel = ThumbnailPanel(image: image, on: screen)
                panel.onOpen = { [weak self, weak panel] in
                    guard let self, let panel else { return }
                    preview.show(image: image, png: png, fileURL: savedURL, copied: copied,
                                 on: panel.screen ?? screen, growingFrom: panel.frame)
                    panel.dismiss()
                }
                panel.show()
                thumbnail = panel
            case .hidden:
                break
            }
        }

        if settings.autoCopy && !copied { showError("Could not copy the screenshot to the clipboard.") }
        if let saveError { showError("Could not save the screenshot: \(saveError.localizedDescription)") }
        returnFocusIfIdle()
    }

    private func showError(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
    }
}
