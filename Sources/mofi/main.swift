// The Swift Programming Language
// https://docs.swift.org/swift-book

import AppKit

DispatchQueue.main.async {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)

    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}

dispatchMain()
