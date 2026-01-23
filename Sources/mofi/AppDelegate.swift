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

class SquareRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        if selectionHighlightStyle != .none {
            let selectionColor = NSColor(white: 0.3, alpha: 1.0)
            selectionColor.setFill()
            let path = NSBezierPath(rect: bounds)
            path.fill()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSTextFieldDelegate,
    NSTableViewDataSource, NSTableViewDelegate
{
    var window: NSPanel?
    var hotKeyRef: EventHotKeyRef?
    var searchField: NSTextField?
    var resultsTableView: NSTableView?
    var resultsScrollView: NSScrollView?

    let allItems = [
        "Firefox",
        "Google Chrome",
        "Safari",
        "Terminal",
        "iTerm2",
        "Visual Studio Code",
        "Xcode",
        "Finder",
        "System Preferences",
        "Spotify",
        "Slack",
        "Discord",
        "Notes",
        "Calendar",
        "Mail",
        "Messages",
        "Photos",
        "Preview",
        "Activity Monitor",
        "Console",
    ]

    var filteredItems: [String] = []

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
        searchField.delegate = self

        // Create results table view
        let resultsTop = window.contentView!.bounds.height - containerHeight - padding - 8
        let scrollView = NSScrollView(
            frame: NSRect(
                x: padding,
                y: padding,
                width: window.contentView!.bounds.width - (padding * 2),
                height: resultsTop - padding
            ))
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autoresizingMask = [.width, .height]
        scrollView.drawsBackground = false

        let tableView = NSTableView()
        tableView.backgroundColor = .clear
        tableView.headerView = nil
        tableView.rowHeight = 32
        tableView.intercellSpacing = NSSize(width: 0, height: 4)
        tableView.selectionHighlightStyle = .regular

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Results"))
        column.width = scrollView.bounds.width
        tableView.addTableColumn(column)

        tableView.dataSource = self
        tableView.delegate = self

        scrollView.documentView = tableView
        window.contentView?.addSubview(scrollView)

        self.resultsTableView = tableView
        self.resultsScrollView = scrollView
        self.window = window

        // Initialize with all items
        filteredItems = allItems
        tableView.reloadData()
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

            // Arrow down
            if event.keyCode == 125 {
                self?.selectNextItem()
                return nil
            }

            // Arrow up
            if event.keyCode == 126 {
                self?.selectPreviousItem()
                return nil
            }

            return event
        }
    }

    func selectNextItem() {
        guard let tableView = resultsTableView else { return }
        let nextRow = tableView.selectedRow + 1
        if nextRow < filteredItems.count {
            tableView.selectRowIndexes(IndexSet(integer: nextRow), byExtendingSelection: false)
            tableView.scrollRowToVisible(nextRow)
        }
    }

    func selectPreviousItem() {
        guard let tableView = resultsTableView else { return }
        let prevRow = tableView.selectedRow - 1
        if prevRow >= 0 {
            tableView.selectRowIndexes(IndexSet(integer: prevRow), byExtendingSelection: false)
            tableView.scrollRowToVisible(prevRow)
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

    // MARK: - NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        guard let searchField = searchField else { return }
        let query = searchField.stringValue.lowercased()

        if query.isEmpty {
            filteredItems = allItems
        } else {
            filteredItems = allItems.filter { fuzzyMatch(query: query, target: $0.lowercased()) }
        }

        resultsTableView?.reloadData()
    }

    func fuzzyMatch(query: String, target: String) -> Bool {
        var targetIndex = target.startIndex
        for char in query {
            guard let foundIndex = target[targetIndex...].firstIndex(of: char) else {
                return false
            }
            targetIndex = target.index(after: foundIndex)
        }
        return true
    }

    // MARK: - NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        return filteredItems.count
    }

    // MARK: - NSTableViewDelegate

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return SquareRowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        let identifier = NSUserInterfaceItemIdentifier("ResultCell")
        var cellView =
            tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView

        if cellView == nil {
            cellView = NSTableCellView()
            cellView?.identifier = identifier

            let textField = NSTextField(labelWithString: "")
            textField.font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
            textField.textColor = .white
            textField.backgroundColor = .clear
            textField.isBordered = false
            textField.translatesAutoresizingMaskIntoConstraints = false

            cellView?.addSubview(textField)
            cellView?.textField = textField

            NSLayoutConstraint.activate([
                textField.leadingAnchor.constraint(equalTo: cellView!.leadingAnchor, constant: 8),
                textField.trailingAnchor.constraint(
                    equalTo: cellView!.trailingAnchor, constant: -8),
                textField.centerYAnchor.constraint(equalTo: cellView!.centerYAnchor),
            ])
        }

        cellView?.textField?.stringValue = filteredItems[row]
        return cellView
    }
}
