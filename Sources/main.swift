import AppKit

// NSApplication holds its delegate weakly; this constant keeps it alive.
let delegate = MainActor.assumeIsolated { AppDelegate() }
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
