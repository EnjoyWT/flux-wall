import AppKit
import FluxWallCore

let app = NSApplication.shared
let delegate = FluxWallAppDelegate()

app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
