import SwiftUI
import AppKit
import Combine
import ServiceManagement

// MARK: - Floating panel

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = Store()
    let state = AppState()
    let settings = Settings.shared
    var panel: FloatingPanel!
    var statusItem: NSStatusItem!
    var bag = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildMainMenu()
        buildPanel()
        buildStatusItem()
        HotKeyCenter.shared.handler = { [weak self] in self?.toggle() }
        bind()

        // If just launched at login (booted under 3 minutes ago) and "open at login" is on, start hidden
        let justBooted = ProcessInfo.processInfo.systemUptime < 180
        if !(justBooted && SMAppService.mainApp.status == .enabled) {
            showPanel()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.flush()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func bind() {
        Publishers.CombineLatest(settings.$hotkeyCode, settings.$hotkeyMods)
            .receive(on: DispatchQueue.main)
            .sink { code, mods in HotKeyCenter.shared.register(keyCode: code, modifiers: mods) }
            .store(in: &bag)

        settings.$appearance
            .receive(on: DispatchQueue.main)
            .sink { NSApp.appearance = $0.nsAppearance }
            .store(in: &bag)

        settings.$hideMenuIcon
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hide in self?.statusItem.isVisible = !hide }
            .store(in: &bag)

        Publishers.MergeMany(
            settings.$language.map { _ in () }.eraseToAnyPublisher(),
            settings.$hotkeyLabel.map { _ in () }.eraseToAnyPublisher(),
            state.$pinned.map { _ in () }.eraseToAnyPublisher()
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.rebuildMenu() }
        .store(in: &bag)
    }

    func buildPanel() {
        let view = ContentView(store: store, state: state, onClose: { [weak self] in self?.hidePanel() })
        let p = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
            styleMask: [.titled, .fullSizeContentView, .resizable, .closable, .nonactivatingPanel],
            backing: .buffered, defer: false)
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.delegate = self
        p.contentView = NSHostingView(rootView: view)
        panel = p
    }

    func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "list.bullet.rectangle",
                                           accessibilityDescription: "CheatSheet")
        statusItem.isVisible = !settings.hideMenuIcon
        rebuildMenu()
    }

    func menuItem(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    func rebuildMenu() {
        let menu = NSMenu()
        menu.addItem(menuItem("\(t("menu_toggle")) (\(settings.hotkeyLabel))", #selector(toggleAction)))
        let pin = menuItem(t("menu_pin"), #selector(togglePin))
        pin.state = state.pinned ? .on : .off
        menu.addItem(pin)
        menu.addItem(menuItem(t("menu_settings"), #selector(openSettings)))
        menu.addItem(.separator())
        menu.addItem(menuItem(t("menu_export"), #selector(exportAction)))
        menu.addItem(menuItem(t("menu_import"), #selector(importAction)))
        menu.addItem(menuItem(t("menu_open"), #selector(revealNotes)))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: t("menu_quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Edit"); editItem.submenu = edit
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = main
    }

    @objc func toggleAction() { toggle() }
    @objc func togglePin() { state.pinned.toggle() }
    @objc func openSettings() { showPanel(openSettings: true) }
    @objc func revealNotes() { NSWorkspace.shared.activateFileViewerSelecting([Store.dataFile]) }
    @objc func exportAction() { report(DataTransfer.exportFile(store)) }
    @objc func importAction() { report(DataTransfer.importFile(store)) }

    func report(_ msg: String?) {
        guard let msg = msg else { return }
        let a = NSAlert()
        a.messageText = msg
        a.runModal()
    }

    func toggle() {
        if panel.isVisible && panel.isKeyWindow { hidePanel() } else { showPanel() }
    }

    func showPanel(openSettings: Bool = false) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let f = screen?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: f.midX - size.width / 2,
                                         y: f.midY - size.height / 2 + f.height * 0.08))
        }
        panel.makeKeyAndOrderFront(nil)
        state.wantSettings = openSettings
        state.focusTick += 1
    }

    func hidePanel() {
        panel.orderOut(nil)
        if !settings.runInBackground { NSApp.terminate(nil) }
    }

    func windowDidResignKey(_ notification: Notification) {
        if !state.pinned && !state.busy { hidePanel() }
    }
}
