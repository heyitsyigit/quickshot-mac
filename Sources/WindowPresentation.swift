import AppKit

extension NSWindow {
    /// Brings the window to the front and focuses it. macOS occasionally ignores activation,
    /// so the window floats above others until it gets focus (`windowDidBecomeKey` → `settleLevel`).
    func presentInFront() {
        NSApp.unhide(nil)
        level = .floating
        activateAndFocus()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.isVisible else { return }
            if !NSApp.isActive { self.activateAndFocus() }
            self.settleLevel()
        }
    }

    /// Returns to the normal window level once focused.
    func settleLevel() {
        if NSApp.isActive && isKeyWindow { level = .normal }
    }

    private func activateAndFocus() {
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }
}
