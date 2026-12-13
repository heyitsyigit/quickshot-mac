import AppKit

/// Small preview in the bottom-right corner. Never takes focus; a click calls `onOpen`.
/// Closes after a timeout, but stays while the mouse is over it.
@MainActor
final class ThumbnailPanel: NSPanel {
    private static let maxSize = NSSize(width: 280, height: 200)
    private static let minSize = NSSize(width: 120, height: 80)
    private static let margin: CGFloat = 20
    private static let visibleSeconds: TimeInterval = 6

    var onOpen: (() -> Void)?

    private let restingFrame: NSRect
    private var timer: Timer?

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(image: NSImage, on screen: NSScreen) {
        let scale = min(1, Self.maxSize.width / image.size.width, Self.maxSize.height / image.size.height)
        let size = NSSize(width: max(Self.minSize.width, image.size.width * scale),
                          height: max(Self.minSize.height, image.size.height * scale))
        let area = screen.visibleFrame
        restingFrame = NSRect(x: area.maxX - size.width - Self.margin, y: area.minY + Self.margin,
                              width: size.width, height: size.height)

        super.init(contentRect: restingFrame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        canHide = false // stay on screen when the app hides to give focus back
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        let view = ThumbnailView(image: image, size: size)
        view.onClick = { [weak self] in
            self?.timer?.invalidate()
            self?.onOpen?()
        }
        view.onDismiss = { [weak self] in self?.dismiss() }
        view.onHover = { [weak self] inside in
            if inside { self?.timer?.invalidate() } else { self?.startTimer() }
        }
        contentView = view
    }

    func show() {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        alphaValue = 0
        setFrame(reduceMotion ? restingFrame : restingFrame.offsetBy(dx: 60, dy: 0), display: true)
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
            animator().alphaValue = 1
            animator().setFrame(restingFrame, display: true)
        }
        startTimer()
    }

    /// Hides without animation (when a new capture starts). `show()` can bring it back.
    func hideNow() {
        timer?.invalidate()
        orderOut(nil)
    }

    func dismiss() {
        timer?.invalidate()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.orderOut(nil) }
        })
    }

    private func startTimer() {
        timer?.invalidate()
        guard isVisible else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.visibleSeconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        }
    }
}

private final class ThumbnailView: NSImageView {
    var onClick: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onHover: ((Bool) -> Void)?

    private let closeButton = NSButton()

    init(image: NSImage, size: NSSize) {
        super.init(frame: NSRect(origin: .zero, size: size))
        self.image = image
        imageScaling = .scaleProportionallyDown
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        layer?.cornerRadius = 10
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        toolTip = "Click to open in a window"
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))

        closeButton.frame = NSRect(x: 6, y: size.height - 28, width: 22, height: 22)
        closeButton.isBordered = false
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")?
            .withSymbolConfiguration(.init(pointSize: 18, weight: .regular)
                .applying(.init(paletteColors: [.white, .black.withAlphaComponent(0.6)])))
        closeButton.toolTip = "Close"
        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.isHidden = true
        addSubview(closeButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func closeClicked() { onDismiss?() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func mouseEntered(with event: NSEvent) {
        closeButton.isHidden = false
        onHover?(true)
    }
    override func mouseExited(with event: NSEvent) {
        closeButton.isHidden = true
        onHover?(false)
    }
}
