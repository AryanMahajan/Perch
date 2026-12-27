import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = AppModel()
    private let levelsItem = NSMenuItem(title: "Show Volume and Brightness in Notch", action: #selector(toggleLevels), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Start at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let tabsMenu = NSMenu()
    private let shortcutMenu = NSMenu()
    private let hotKey = HotKey()
    private var notch: NotchController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        notch = NotchController(model: model)
        hotKey.onPress = { [weak self] in self?.notch?.toggleFromKeyboard() }
        hotKey.start()
        NSApp.mainMenu = Self.editMenu()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.menuBarIcon()
        let menu = NSMenu()
        menu.delegate = self
        levelsItem.target = self
        loginItem.target = self
        tabsMenu.delegate = self
        menu.addItem(withTitle: "Tabs", action: nil, keyEquivalent: "").submenu = tabsMenu
        for choice in HotKey.Choice.allCases {
            let item = shortcutMenu.addItem(withTitle: choice.title, action: #selector(chooseShortcut(_:)), keyEquivalent: "")
            item.representedObject = choice.rawValue
            item.target = self
        }
        menu.addItem(withTitle: "Open with Shortcut", action: nil, keyEquivalent: "").submenu = shortcutMenu
        menu.addItem(levelsItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Perch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    func applicationWillTerminate(_ notification: Notification) { model.notes.save() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === tabsMenu {
            updateTabsMenu()
            return
        }
        for item in shortcutMenu.items { item.state = item.representedObject as? String == hotKey.choice.rawValue ? .on : .off }
        levelsItem.state = model.levels.isEnabled ? .on : .off
        loginItem.state = LoginItem.isEnabled ? .on : .off
    }

    @objc private func chooseShortcut(_ sender: NSMenuItem) {
        if let choice = (sender.representedObject as? String).flatMap(HotKey.Choice.init) { hotKey.choose(choice) }
    }

    private func updateTabsMenu() {
        tabsMenu.removeAllItems()
        for module in model.tabs.arranged(model.modules) {
            let item = tabsMenu.addItem(withTitle: module.title, action: #selector(toggleTab(_:)), keyEquivalent: "")
            item.representedObject = module.id
            item.state = model.tabs.isVisible(module.id, in: model.modules) ? .on : .off
            item.target = self
        }
        tabsMenu.addItem(.separator())
        tabsMenu.addItem(withTitle: "Show All in Standard Order", action: #selector(resetTabs), keyEquivalent: "").target = self
    }

    @objc private func toggleTab(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { model.tabs.toggle(id, in: model.modules) }
    }

    @objc private func resetTabs() { model.tabs.reset() }

    @objc private func toggleLevels() { model.levels.toggle() }

    @objc private func toggleLogin() { LoginItem.toggle() }

    private static func menuBarIcon() -> NSImage? {
        let image = Bundle.main.image(forResource: "MenuBarIcon") ?? NSImage(systemSymbolName: "bird", accessibilityDescription: nil)
        image?.size = NSSize(width: 18, height: 18)
        // Lets macOS colour it to suit the menu bar.
        image?.isTemplate = true
        image?.accessibilityDescription = "Perch"
        return image
    }

    /// Never visible, but without it Command-C, V, X, A and Z don't work in text fields.
    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem())
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }
}
