import AppKit

let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let desk=Desk()
app.delegate=desk
app.run()
