import AppKit
import Carbon.HIToolbox
import Combine
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let settings = AppSettings()
    private lazy var store = ClipboardStore(cap: settings.historyLimit)
    private lazy var monitor = ClipboardMonitor(store: store, settings: settings)
    private lazy var panelController = PanelController(settings: settings)
    private var hotKey: HotKey?
    private var statusItem: NSStatusItem?
    private var showHistoryMenuItem: NSMenuItem?
    private var settingsWindow: NSWindow?
    private var settingsSubscriptions = Set<AnyCancellable>()
    private var appliedMonitoringEnabled: Bool?
    private var appliedMenuBarIconVisible: Bool?
    private var appliedHistoryLimit: Int?
    private var appliedWindowHeight: Int?
    private var appliedHotKeyCode: UInt32?
    private var appliedHotKeyModifiers: UInt32?
    private var appliedLaunchAtLogin: Bool?

    /// The app that was frontmost when the panel opened — where we paste back into.
    private var pasteTarget: PasteTarget?
    private let paster = Paster()

    func applicationDidFinishLaunching(_ notification: Notification) {
        refreshLaunchAtLoginStatus()
        setupStatusItem()
        setupPanel()
        setupMonitor()
        setupHotKey()
        observeSettings()
        promptForAccessibilityIfNeeded()
    }

    // MARK: - Setup

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "doc.on.clipboard",
                                     accessibilityDescription: "ClipHistory")
        let menu = NSMenu()
        let showHistoryItem = NSMenuItem(
            title: "Show History  \(settings.hotKeyDisplayString)",
            action: #selector(showPanel),
            keyEquivalent: ""
        )
        menu.addItem(showHistoryItem)
        showHistoryMenuItem = showHistoryItem
        menu.addItem(withTitle: "Settings…", action: #selector(showSettingsWindow), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Clear History", action: #selector(clearHistory), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ClipHistory", action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        item.menu = menu
        item.isVisible = settings.menuBarIconVisible
        statusItem = item
        appliedMenuBarIconVisible = settings.menuBarIconVisible
    }

    private func setupPanel() {
        panelController.model.store = store
        panelController.model.onMissing = { [weak self] in
            self?.panelController.showNotice("记录已失效或读取失败。")
            self?.panelController.model.refresh()
        }
        panelController.model.onOpenSettings = { [weak self] in
            guard let self else { return }
            self.panelController.hide()
            self.showSettingsWindow()
        }
        panelController.model.onPick = { [weak self] item in self?.paste(item) }
        panelController.model.onClose = { [weak self] in self?.panelController.hide() }
        panelController.model.onDelete = { [weak self] item in
            guard let self else { return }
            guard self.store.delete(id: item.id) else { self.storageError(); return }
            self.panelController.model.refresh()
        }
        panelController.model.onTogglePin = { [weak self] item in
            guard let self else { return }
            guard self.store.setPinned(id: item.id, pinned: !item.pinned) else { self.storageError(); return }
            self.panelController.model.refresh()
        }
    }

    private func setupMonitor() {
        monitor.onFailure = { [weak self] in self?.storageError() }
        monitor.onChange = { [weak self] in
            guard let self, self.panelController.isVisible else { return }
            self.panelController.model.refresh()
        }
        appliedHistoryLimit = settings.historyLimit
        if settings.monitoringEnabled { monitor.start() }
        appliedMonitoringEnabled = settings.monitoringEnabled
    }

    private func setupHotKey() {
        registerHotKey()
    }

    private func observeSettings() {
        settings.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.applySettings() }
            }
            .store(in: &settingsSubscriptions)
    }

    private func applySettings() {
        if hotKey == nil && !settings.menuBarIconVisible { settings.menuBarIconVisible = true }
        if appliedMenuBarIconVisible != settings.menuBarIconVisible {
            statusItem?.isVisible = settings.menuBarIconVisible
            appliedMenuBarIconVisible = settings.menuBarIconVisible
        }

        if appliedMonitoringEnabled != settings.monitoringEnabled {
            if settings.monitoringEnabled { monitor.start() } else { monitor.stop() }
            appliedMonitoringEnabled = settings.monitoringEnabled
        }

        if appliedHistoryLimit != settings.historyLimit {
            if store.setCap(settings.historyLimit) {
                appliedHistoryLimit = settings.historyLimit
            } else {
                settings.historyLimit = appliedHistoryLimit ?? 200
                storageError()
            }
            if panelController.isVisible {
                panelController.model.refresh()
            }
        }

        if appliedWindowHeight != settings.windowHeight {
            panelController.updateWindowHeight(settings.windowHeight)
            appliedWindowHeight = settings.windowHeight
        }

        if appliedHotKeyCode != settings.hotKeyCode ||
            appliedHotKeyModifiers != settings.hotKeyModifiers {
            registerHotKey()
        }

        applyLaunchAtLoginSetting()
    }

    private func registerHotKey() {
        let oldCode = appliedHotKeyCode
        let oldModifiers = appliedHotKeyModifiers
        hotKey = nil
        func install(_ code: UInt32, _ mods: UInt32) -> HotKey? {
            let candidate = HotKey(keyCode: code, modifiers: mods) { [weak self] in self?.showPanel() }
            return candidate.registrationStatus == noErr ? candidate : nil
        }
        hotKey = install(settings.hotKeyCode, settings.hotKeyModifiers)
        if hotKey == nil {
            if let oldCode, let oldModifiers {
                hotKey = install(oldCode, oldModifiers)
                settings.hotKeyCode = oldCode
                settings.hotKeyModifiers = oldModifiers
            }
            if hotKey == nil {
                statusItem?.isVisible = true
                settings.menuBarIconVisible = true
                appliedMenuBarIconVisible = true
            }
            settings.hotKeyStatusMessage = hotKey == nil ? "快捷键不可用，请从菜单栏重新设置。" : "快捷键冲突，已恢复原组合。"
        } else {
            settings.hotKeyStatusMessage = nil
        }
        appliedHotKeyCode = settings.hotKeyCode
        appliedHotKeyModifiers = settings.hotKeyModifiers
        showHistoryMenuItem?.title = hotKey == nil ? "Show History" : "Show History  \(settings.hotKeyDisplayString)"
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettingsWindow()
        return true
    }

    private func refreshLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        let enabled = status == .enabled || status == .requiresApproval
        settings.launchAtLogin = enabled
        settings.loginStatusMessage = status == .requiresApproval
            ? "请在系统设置的“通用 → 登录项”中允许 ClipHistory。"
            : nil
        appliedLaunchAtLogin = enabled
    }

    private func applyLaunchAtLoginSetting() {
        guard appliedLaunchAtLogin != settings.launchAtLogin else { return }
        let desiredValue = settings.launchAtLogin
        do {
            if desiredValue {
                try SMAppService.mainApp.register()
                settings.loginStatusMessage = SMAppService.mainApp.status == .requiresApproval
                    ? "请在系统设置的“通用 → 登录项”中允许 ClipHistory。"
                    : nil
            } else {
                try SMAppService.mainApp.unregister()
                settings.loginStatusMessage = nil
            }
            appliedLaunchAtLogin = desiredValue
        } catch {
            appliedLaunchAtLogin = !desiredValue
            settings.launchAtLogin = !desiredValue
            settings.loginStatusMessage = "登录启动设置失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Actions

    @objc private func showPanel() {
        guard !panelController.isVisible else { return }
        paster.cancel()
        pasteTarget = PasteTarget()
        panelController.model.needsPermission = !Paster.canPaste
        monitor.poll()
        panelController.model.query = ""
        panelController.model.expandedItem = nil
        panelController.model.selection = 0      // always reopen on the newest item
        panelController.model.refresh(reset: true)
        panelController.show()
    }

    @objc private func showSettingsWindow() {
        paster.cancel()
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 560, height: 700),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "ClipHistory 设置"
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: SettingsView(
                settings: settings,
                openLoginItems: { SMAppService.openSystemSettingsLoginItems() }
            ))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        settingsWindow = nil
    }

    private func paste(_ item: ClipItem) {
        guard panelController.isVisible else { return }
        let copyOnly = NSEvent.modifierFlags.contains(.option)
        let board = NSPasteboard.general
        let version = board.changeCount
        guard monitor.poll(), board.changeCount == version,
              panelController.model.ids.contains(item.id) else {
            panelController.showNotice("剪贴板或记录已变化，请重新选择。")
            return
        }
        let image = item.kind == .image ? store.fullData(for: item.id) : nil
        guard board.changeCount == version, item.write(to: board, imageData: { image }) else {
            panelController.showNotice("无法读取这条记录，未粘贴。")
            return
        }
        let changeCount = board.changeCount
        monitor.syncChangeCount()
        panelController.hide()
        guard !copyOnly else { return }
        paster.paste(into: pasteTarget, changeCount: changeCount) { [weak self] message in
            self?.panelController.showNotice(message)
        }
    }

    @objc private func clearHistory() {
        let alert = NSAlert()
        alert.messageText = "清空剪贴板历史？"
        alert.informativeText = "删除后无法撤销。系统剪贴板中的当前内容会保留。"
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "清空未固定记录")
        alert.addButton(withTitle: "清空全部（含固定）").hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        guard response == .alertSecondButtonReturn || response == .alertThirdButtonReturn else { return }
        guard store.clear(includingPinned: response == .alertThirdButtonReturn) else { storageError(); return }
        panelController.model.releaseContent()
        if panelController.isVisible { panelController.model.refresh() }
    }

    private var lastError = Date.distantPast
    private func storageError() {
        guard Date().timeIntervalSince(lastError) > 5 else { return }
        lastError = Date()
        panelController.showNotice("保存历史失败，请检查磁盘空间或稍后重试。")
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func promptForAccessibilityIfNeeded() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let trusted = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
        NSLog("ClipHistory: Accessibility=\(trusted), paste events=\(Paster.canPaste)")
        if !trusted {
            NSLog("ClipHistory: Accessibility permission required to paste with ⌘V. "
                + "Grant it in System Settings ▸ Privacy & Security ▸ Accessibility.")
        }
    }
}
