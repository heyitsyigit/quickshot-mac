import AppKit

enum Clipboard {
    /// Writes both PNG and TIFF so the image can be pasted into any app.
    @discardableResult
    static func copy(png: Data, to pasteboard: NSPasteboard = .general) -> Bool {
        let item = NSPasteboardItem()
        item.setData(png, forType: .png)
        if let tiff = NSBitmapImageRep(data: png)?.tiffRepresentation {
            item.setData(tiff, forType: .tiff)
        }
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }
}
