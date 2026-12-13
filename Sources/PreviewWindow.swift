import AppKit
import QuartzCore

/// Shows the screenshot in a large, Preview-like window. A single window is reused.
@MainActor
final class PreviewWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    private static let penItem = NSToolbarItem.Identifier("pen")
    private static let colorItem = NSToolbarItem.Identifier("color")
    private static let copyItem = NSToolbarItem.Identifier("copy")
    private static let revealItem = NSToolbarItem.Identifier("reveal")
    private static let minContentSize = NSSize(width: 480, height: 320)
    private static let padding: CGFloat = 24
    private static let appearScale: CGFloat = 0.65
    private static let appearRise: CGFloat = 60
    private static let springSpeed = 14.0    // higher is faster
    private static let springDamping = 0.75  // lower is bouncier (between 0 and 1)

    var onClose: (() -> Void)?

    private let scrollView = NSScrollView()
    private let imageView = NSImageView()
    private let canvas = PenCanvas(frame: .zero)
    private let penButton = NSButton()
    private let colorWell = NSColorWell(style: .minimal)
    private var original = Data()
    private var png = Data() // the original plus committed pen strokes
    private var autoCopy = false
    private var commitTimer: Timer?
    private var fileURL: URL?
    private var displayLink: CADisplayLink?
    private var appearStart: CFTimeInterval = 0
    private var appearFrom = NSRect.zero
    private var appearTo = NSRect.zero

    init() {
        let window = PreviewWindow(contentRect: NSRect(origin: .zero, size: Self.minContentSize),
                                   styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                   backing: .buffered, defer: false)
        super.init(window: window)
        window.isReleasedWhenClosed = false
        window.contentMinSize = Self.minContentSize
        window.collectionBehavior = [.moveToActiveSpace]
        window.animationBehavior = .none // we have our own effect
        window.tabbingMode = .disallowed
        window.delegate = self

        imageView.imageScaling = .scaleAxesIndependently
        imageView.addSubview(canvas)
        canvas.onChange = { [weak self] in self?.scheduleCommit() }
        NotificationCenter.default.addObserver(self, selector: #selector(commitEdits),
                                               name: NSApplication.willTerminateNotification, object: nil)

        penButton.image = NSImage(systemSymbolName: "pencil.tip", accessibilityDescription: "Pen")
        penButton.bezelStyle = .toolbar
        penButton.setButtonType(.pushOnPushOff)
        penButton.target = self
        penButton.action = #selector(togglePen(_:))
        colorWell.color = canvas.color
        colorWell.target = self
        colorWell.action = #selector(pickColor(_:))
        colorWell.widthAnchor.constraint(equalToConstant: 32).isActive = true
        colorWell.heightAnchor.constraint(equalToConstant: 20).isActive = true

        scrollView.contentView = CenteringClipView()
        scrollView.documentView = imageView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.05
        scrollView.maxMagnification = 10
        scrollView.backgroundColor = .underPageBackgroundColor
        window.contentView = scrollView

        let toolbar = NSToolbar(identifier: "preview")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.toolbarStyle = .unified
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(image: NSImage, png: Data, fileURL: URL?, copied: Bool, on screen: NSScreen, growingFrom origin: NSRect? = nil) {
        guard let window else { return }
        commitTimer?.invalidate()
        commitTimer = nil
        canvas.reset()
        setPen(true)
        original = png
        autoCopy = copied
        self.png = png
        self.fileURL = fileURL
        window.title = fileURL?.lastPathComponent ?? "Screenshot"
        window.subtitle = copied ? "Copied to clipboard" : ""

        imageView.image = image
        imageView.setFrameSize(image.size)

        // Actual size, scaled down proportionally if it would exceed 85% of the screen.
        let area = screen.visibleFrame
        let chrome = window.frame.height - window.contentLayoutRect.height
        let maxSize = NSSize(width: area.width * 0.85, height: area.height * 0.85 - chrome)
        let scale = min(1, (maxSize.width - Self.padding * 2) / image.size.width,
                        (maxSize.height - Self.padding * 2) / image.size.height)
        let size = NSSize(width: max(Self.minContentSize.width, image.size.width * scale + Self.padding * 2),
                          height: max(Self.minContentSize.height, image.size.height * scale + Self.padding * 2) + chrome)
        appear(at: NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                          width: size.width, height: size.height), growingFrom: origin)
    }

    /// Opening effect: the window rises, grows and springs into place.
    /// Grows out of `origin` (the thumbnail) if given. With Reduce Motion on, it only fades in.
    private func appear(at frame: NSRect, growingFrom origin: NSRect?) {
        guard let window else { return }
        displayLink?.invalidate()
        displayLink = nil

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let inset = (1 - Self.appearScale) / 2
        appearTo = frame
        appearFrom = reduceMotion ? frame : origin ?? frame
            .insetBy(dx: frame.width * inset, dy: frame.height * inset)
            .offsetBy(dx: 0, dy: -Self.appearRise)

        window.alphaValue = 0
        window.setFrame(appearFrom, display: true)
        zoomToFit(nil)
        present()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            window.animator().alphaValue = 1
        }
        guard !reduceMotion else { return }
        // NSWindow's own animation cannot overshoot its target, so drive the spring frame by frame.
        appearStart = CACurrentMediaTime()
        displayLink = scrollView.displayLink(target: self, selector: #selector(stepAppear))
        displayLink?.add(to: .main, forMode: .common)
    }

    @objc private func stepAppear(_ link: CADisplayLink) {
        guard let window, window.isVisible else { return finishAppear() }
        let time = CACurrentMediaTime() - appearStart
        let decay = exp(-Self.springDamping * Self.springSpeed * time)
        guard decay > 0.002 else { return finishAppear() }

        // Damped spring: starts at 0, slightly overshoots 1, settles at 1.
        let root = (1 - Self.springDamping * Self.springDamping).squareRoot()
        let angle = Self.springSpeed * root * time
        let progress = CGFloat(1 - decay * (cos(angle) + Self.springDamping / root * sin(angle)))
        func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * progress }
        window.setFrame(NSRect(x: mix(appearFrom.minX, appearTo.minX), y: mix(appearFrom.minY, appearTo.minY),
                               width: mix(appearFrom.width, appearTo.width),
                               height: mix(appearFrom.height, appearTo.height)), display: true)
    }

    private func finishAppear() {
        displayLink?.invalidate()
        displayLink = nil
        window?.setFrame(appearTo, display: true)
    }

    func present() {
        window?.presentInFront()
    }

    // MARK: Commands (menu and toolbar)

    @objc func copy(_ sender: Any?) {
        commitEdits()
        window?.subtitle = Clipboard.copy(png: png) ? "Copied to clipboard" : "Copy failed"
    }

    @objc func revealInFinder(_ sender: Any?) {
        guard let fileURL else { return }
        commitEdits()
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }

    @objc func zoomIn(_ sender: Any?) { scrollView.animator().magnification *= 1.25 }
    @objc func zoomOut(_ sender: Any?) { scrollView.animator().magnification /= 1.25 }

    @objc func zoomToFit(_ sender: Any?) {
        guard let image = imageView.image, let window else { return }
        let area = window.contentLayoutRect.size
        scrollView.magnification = min(1, (area.width - Self.padding * 2) / image.size.width,
                                       (area.height - Self.padding * 2) / image.size.height)
    }

    // MARK: Pen

    @objc func togglePen(_ sender: Any?) { setPen(!canvas.isDrawing) }
    @objc func undoStroke(_ sender: Any?) { canvas.undo() }
    @objc func redoStroke(_ sender: Any?) { canvas.redo() }

    @objc private func pickColor(_ sender: NSColorWell) {
        canvas.color = sender.color
        setPen(true)
    }

    private func setPen(_ on: Bool) {
        canvas.isDrawing = on
        penButton.state = on ? .on : .off
    }

    /// Encoding a large image takes a moment, so wait for a pause between strokes.
    private func scheduleCommit() {
        commitTimer?.invalidate()
        commitTimer = Timer.scheduledTimer(timeInterval: 0.5, target: self, selector: #selector(commitAfterPause),
                                           userInfo: nil, repeats: false)
    }

    @objc private func commitAfterPause() {
        if canvas.isMidStroke { scheduleCommit() } else { commitEdits() }
    }

    /// Brings the clipboard and the saved file up to date with the pen strokes, if any are pending.
    @objc func commitEdits() {
        guard commitTimer != nil else { return }
        commitTimer?.invalidate()
        commitTimer = nil

        guard let edited = canvas.canUndo ? canvas.flattened(onto: original) : original else {
            window?.subtitle = "Could not apply the edits"
            return
        }
        png = edited
        var status = "Edited"
        if autoCopy { status = Clipboard.copy(png: png) ? "Copied to clipboard" : "Copy failed" }
        if let fileURL {
            do {
                try ScreenshotStore.overwrite(fileURL, with: png)
            } catch {
                status = "Could not save the edits: \(error.localizedDescription)"
            }
        }
        window?.subtitle = status
    }

    // MARK: Window

    func windowDidResize(_ notification: Notification) { zoomToFit(nil) }
    func windowDidBecomeKey(_ notification: Notification) { window?.settleLevel() }
    func windowDidResignKey(_ notification: Notification) { commitEdits() }
    func windowWillClose(_ notification: Notification) {
        commitEdits()
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.orderOut(nil) }
        onClose?()
    }

    // MARK: Toolbar

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.penItem, Self.colorItem, .space, Self.revealItem, Self.copyItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        func configure(_ label: String, symbol: String, action: Selector) {
            item.label = label
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            item.isBordered = true
            item.target = self
            item.action = action
        }
        switch id {
        case Self.penItem:
            item.label = "Pen"
            item.view = penButton
        case Self.colorItem:
            item.label = "Pen Color"
            item.view = colorWell
        case Self.copyItem:
            configure("Copy", symbol: "doc.on.doc", action: #selector(copy(_:)))
        case Self.revealItem:
            configure("Show in Finder", symbol: "folder", action: #selector(revealInFinder(_:)))
        default:
            return nil
        }
        item.toolTip = id == Self.penItem ? "Pen (P)" : item.label
        return item
    }
}

extension PreviewWindowController: NSToolbarItemValidation, NSMenuItemValidation {
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool { item.itemIdentifier != Self.revealItem || fileURL != nil }
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(revealInFinder(_:)): return fileURL != nil
        case #selector(undoStroke(_:)): return canvas.canUndo
        case #selector(redoStroke(_:)): return canvas.canRedo
        case #selector(togglePen(_:)): item.state = canvas.isDrawing ? .on : .off
        default: break
        }
        return true
    }
}

private final class PreviewWindow: NSWindow {
    /// Esc closes the window.
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

/// Centers the image when it is smaller than the window.
private final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposed: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposed)
        guard let document = documentView?.frame else { return rect }
        // contentInsets (the toolbar area) scale with magnification.
        let scale = frame.width > 0 ? bounds.width / frame.width : 1
        let top = contentInsets.top * scale
        if document.width < rect.width { rect.origin.x = (document.width - rect.width) / 2 }
        if document.height < rect.height - top { rect.origin.y = (document.height - rect.height + top) / 2 }
        return rect
    }
}
