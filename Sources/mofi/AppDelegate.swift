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

struct LauncherItem {
    let name: String
    let action: @MainActor () -> Void

    static func app(at url: URL) -> LauncherItem {
        let name = url.deletingPathExtension().lastPathComponent
        return LauncherItem(name: name) {
            NSWorkspace.shared.openApplication(
                at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    static func powerAction(name: String, command: String, arguments: [String] = []) -> LauncherItem
    {
        return LauncherItem(name: name) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: command)
            process.arguments = arguments
            try? process.run()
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

    var allItems: [LauncherItem] = []
    var filteredItems: [LauncherItem] = []

    func loadItems() {
        var items: [LauncherItem] = []

        // Search for applications
        let appDirectories = [
            "/Applications",
            "/System/Applications",
            NSHomeDirectory() + "/Applications",
        ]

        let fileManager = FileManager.default
        for directory in appDirectories {
            findApps(in: directory, fileManager: fileManager, items: &items)
        }
    }

    func findApps(in path: String, fileManager: FileManager, items: inout [LauncherItem]) {
        // Resolve symlinks first
        let resolvedPath = (path as NSString).resolvingSymlinksInPath

        guard let contents = try? fileManager.contentsOfDirectory(atPath: resolvedPath) else {
            return
        }

        for item in contents {
            let fullPath = (resolvedPath as NSString).appendingPathComponent(item)
            let resolvedFullPath = (fullPath as NSString).resolvingSymlinksInPath

            if resolvedFullPath.hasSuffix(".app") {
                let url = URL(fileURLWithPath: resolvedFullPath)
                items.append(LauncherItem.app(at: url))
            } else {
                // Check if it's a directory and recurse
                var isDir: ObjCBool = false
                if fileManager.fileExists(atPath: resolvedFullPath, isDirectory: &isDir),
                    isDir.boolValue
                {
                    findApps(in: resolvedFullPath, fileManager: fileManager, items: &items)
                }
            }
        }

        // Add power management options
        items.append(
            LauncherItem.powerAction(
                name: "Sleep",
                command: "/usr/bin/pmset",
                arguments: ["sleepnow"]
            ))
        items.append(
            LauncherItem.powerAction(
                name: "Lock Screen",
                command: "/usr/bin/pmset",
                arguments: ["displaysleepnow"]
            ))
        items.append(
            LauncherItem.powerAction(
                name: "Restart",
                command: "/usr/bin/osascript",
                arguments: ["-e", "tell app \"System Events\" to restart"]
            ))
        items.append(
            LauncherItem.powerAction(
                name: "Shut Down",
                command: "/usr/bin/osascript",
                arguments: ["-e", "tell app \"System Events\" to shut down"]
            ))
        items.append(
            LauncherItem.powerAction(
                name: "Log Out",
                command: "/usr/bin/osascript",
                arguments: ["-e", "tell app \"System Events\" to log out"]
            ))

        // Sort alphabetically
        items.sort { $0.name.lowercased() < $1.name.lowercased() }

        allItems = items
        filteredItems = items
    }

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

        // Load and display items
        loadItems()
        tableView.reloadData()
        selectFirstItem()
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

            // Enter key
            if event.keyCode == 36 {
                self?.executeSelectedItem()
                return nil
            }

            return event
        }
    }

    func executeSelectedItem() {
        guard let tableView = resultsTableView else { return }
        let selectedRow = tableView.selectedRow
        guard selectedRow >= 0, selectedRow < filteredItems.count else { return }

        let item = filteredItems[selectedRow]
        item.action()

        // Reset for next time
        resetSearch()

        // Hide window (in release mode, in debug we quit anyway)
        if !isDebugMode {
            hideWindow()
        }
    }

    func resetSearch() {
        searchField?.stringValue = ""
        filteredItems = allItems
        resultsTableView?.reloadData()
        selectFirstItem()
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
            filteredItems = allItems.filter {
                fuzzyMatch(query: query, target: $0.name.lowercased())
            }
        }

        resultsTableView?.reloadData()
        selectFirstItem()
    }

    func selectFirstItem() {
        guard let tableView = resultsTableView, !filteredItems.isEmpty else { return }
        tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        tableView.scrollRowToVisible(0)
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

        cellView?.textField?.stringValue = filteredItems[row].name
        return cellView
    }
}
