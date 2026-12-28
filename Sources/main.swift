import AppKit
let station=Application()
let app=NSApplication.shared
app.delegate=station
app.setActivationPolicy(station.verify ? .accessory:.regular)
app.run()
