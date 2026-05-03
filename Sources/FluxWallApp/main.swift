import AppKit
import FluxWallCore

let app = NSApplication.shared
let delegate = FluxWallAppDelegate(runtime: .shared)

app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
