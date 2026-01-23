// The Swift Programming Language
// https://docs.swift.org/swift-book

import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()

app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
