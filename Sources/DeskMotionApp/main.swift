import AppKit
import DeskMotion

let app = NSApplication.shared
let delegate = DeskMotionAppDelegate()

app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
