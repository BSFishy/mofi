import AppKit
import Carbon.HIToolbox

#if DEBUG
    let isDebugMode = true
#else
    let isDebugMode = false
#endif

class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSPanel?
    var hotKeyRef: EventHotKeyRef?
    var searchField: NSTextField?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupWindow()
        setupLocalKeyHandler()

        if isDebugMode {
            // Dev mode: show window immediately
            showWindow()
        } else {
            // Release mode: start hidden, use global hotkey
            setupGlobalHotkey()
            window?.orderOut(nil)
        }
    }

    func setupWindow() {
        let window = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
            styleMask: [.borderless], backing: .buffered, defer: false
        )

        window.isFloatingPanel = true
        window.level = .floating
        window.becomesKeyOnlyIfNeeded = false
        window.backgroundColor = .black
        window.center()

        // Container view for background + padding
        let padding: CGFloat = 12
        let containerHeight: CGFloat = 40
        let innerPadding: CGFloat = 8

        let container = NSView(
            frame: NSRect(
                x: padding,
                y: window.contentView!.bounds.height - containerHeight - padding,
                width: window.contentView!.bounds.width - (padding * 2),
                height: containerHeight
            ))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor(white: 0.15, alpha: 1.0).cgColor
        container.autoresizingMask = [.width, .minYMargin]

        // Create search field
        let searchField = NSTextField(
            frame: NSRect(
                x: innerPadding,
                y: innerPadding,
                width: container.bounds.width - (innerPadding * 2),
                height: container.bounds.height - (innerPadding * 2)
            ))
        searchField.placeholderString = "Search..."
        searchField.font = NSFont.monospacedSystemFont(ofSize: 18, weight: .regular)
        searchField.textColor = .white
        searchField.backgroundColor = .clear
        searchField.drawsBackground = false
        searchField.isBordered = false
        searchField.focusRingType = .none
        searchField.cell?.wraps = false
        searchField.cell?.isScrollable = true
        searchField.autoresizingMask = [.width]

        container.addSubview(searchField)
        window.contentView?.addSubview(container)
        self.searchField = searchField
        self.window = window
    }

    func setupGlobalHotkey() {
        // Register hotkey ID
        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x4D4F_4649)  // "MOFI"
        hotKeyID.id = 1

        // Install handler
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, _) -> OSStatus in
                var hotKeyID = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil,
                    &hotKeyID)

                if hotKeyID.id == 1 {
                    DispatchQueue.main.async {
                        if let delegate = NSApp.delegate as? AppDelegate {
                            delegate.toggleWindow()
                        }
                    }
                }
                return noErr
            }, 1, &eventType, nil, nil)

        // Register Ctrl+Space (keycode 49 = space)
        let modifiers = UInt32(controlKey)
        RegisterEventHotKey(49, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    func setupLocalKeyHandler() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {  // Escape key
                if isDebugMode {
                    NSApplication.shared.terminate(nil)
                } else {
                    self?.hideWindow()
                }
                return nil
            }
            return event
        }
    }

    func toggleWindow() {
        guard let window = window else { return }

        if window.isVisible {
            hideWindow()
        } else {
            showWindow()
        }
    }

    func showWindow() {
        guard let window = window else { return }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // Focus the search field
        if let searchField = searchField {
            window.makeFirstResponder(searchField)
        }
    }

    func hideWindow() {
        window?.orderOut(nil)
    }
}
