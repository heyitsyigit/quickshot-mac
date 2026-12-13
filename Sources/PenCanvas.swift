import AppKit

/// Transparent layer over the screenshot that records pen strokes, in image coordinates.
@MainActor
final class PenCanvas: NSView {
    private struct Stroke {
        let path: NSBezierPath
        let color: NSColor
    }

    private static let penWidth: CGFloat = 4 // on screen; zoom in to draw finer lines

    var onChange: (() -> Void)?
    var color = NSColor.systemRed
    var isDrawing = false {
        didSet { window?.invalidateCursorRects(for: self) }
    }
    var isMidStroke: Bool { current != nil }
    var canUndo: Bool { !strokes.isEmpty }
    var canRedo: Bool { !undone.isEmpty }

    private var strokes: [Stroke] = []
    private var undone: [Stroke] = []
    private var current: Stroke?
    private var lastPoint = NSPoint.zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        clipsToBounds = true
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func reset() {
        strokes = []
        undone = []
        current = nil
        needsDisplay = true
    }

    func undo() {
        guard let stroke = strokes.popLast() else { return }
        undone.append(stroke)
        changed()
    }

    func redo() {
        guard let stroke = undone.popLast() else { return }
        strokes.append(stroke)
        changed()
    }

    private func changed() {
        needsDisplay = true
        onChange?()
    }

    /// The screenshot with the strokes drawn in, at its original pixel size, scale and color space.
    func flattened(onto png: Data) -> Data? {
        guard let source = NSBitmapImageRep(data: png), let image = source.cgImage else { return nil }
        func makeContext(_ space: CGColorSpace?) -> CGContext? {
            guard let space else { return nil }
            return CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                             space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let context = makeContext(image.colorSpace) ?? makeContext(CGColorSpace(name: CGColorSpace.sRGB)) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.scaleBy(x: CGFloat(image.width) / source.size.width, y: CGFloat(image.height) / source.size.height)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        drawStrokes()
        NSGraphicsContext.restoreGraphicsState()

        guard let result = context.makeImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: result)
        rep.size = source.size
        return rep.representation(using: .png, properties: [:])
    }

    private func drawStrokes() {
        for stroke in strokes + (current.map { [$0] } ?? []) {
            stroke.color.setStroke()
            stroke.path.stroke()
        }
    }

    // MARK: View

    override func draw(_ dirtyRect: NSRect) { drawStrokes() }

    /// Lets events through to the image while the pen is off.
    override func hitTest(_ point: NSPoint) -> NSView? { isDrawing ? super.hitTest(point) : nil }

    override func resetCursorRects() {
        if isDrawing { addCursorRect(visibleRect, cursor: .crosshair) }
    }

    override func mouseDown(with event: NSEvent) {
        let path = NSBezierPath()
        path.lineWidth = Self.penWidth / (enclosingScrollView?.magnification ?? 1)
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        lastPoint = convert(event.locationInWindow, from: nil)
        path.move(to: lastPoint)
        path.line(to: lastPoint) // a plain click leaves a dot
        // Fix adaptive colors such as systemRed now, so the saved image matches what is on screen.
        var fixedColor = color
        effectiveAppearance.performAsCurrentDrawingAppearance {
            fixedColor = color.usingColorSpace(.displayP3) ?? color
        }
        current = Stroke(path: path, color: fixedColor)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let path = current?.path else { return }
        // Curving through the midpoints rounds off corners between mouse samples.
        let point = convert(event.locationInWindow, from: nil)
        path.curve(to: NSPoint(x: (lastPoint.x + point.x) / 2, y: (lastPoint.y + point.y) / 2),
                   controlPoint: lastPoint)
        lastPoint = point
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let stroke = current else { return }
        stroke.path.line(to: lastPoint)
        current = nil
        strokes.append(stroke)
        undone = []
        changed()
    }
}
