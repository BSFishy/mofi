import AppKit
import Carbon.HIToolbox

#if DEBUG
let isDebugMode = true
#else
let isDebugMode = false
#endif

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSPanel?
    var hotKeyRef: EventHotKeyRef?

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
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
            styleMask: [.borderless], backing: .buffered, defer: false
        )

        window.isFloatingPanel = true
        window.level = .floating
        window.becomesKeyOnlyIfNeeded = false
        window.backgroundColor = .black
        window.center()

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
    }

    func hideWindow() {
        window?.orderOut(nil)
    }
}
