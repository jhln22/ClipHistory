import AppKit
import SwiftUI

/// An NSPanel that is allowed to become key (so the search field can receive
/// typing) even though the app is a background/accessory agent.
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the floating history panel and bridges it to the SwiftUI view + model.
final class PanelController: NSObject, NSWindowDelegate {
    let model = PanelModel()
    private let settings: AppSettings
    private var panel: KeyablePanel?
    private var keyMonitor: Any?
    private var notice: NSPanel?
    private let pins = SidePanel()
    private let preview = SidePanel()
    private var pending: DispatchWorkItem?
    private var previewID: Int64?
    private var insidePreview = false
    private var hiding = false

    // Virtual key codes.
    private let kP: UInt16 = 35, kUp: UInt16 = 126, kDown: UInt16 = 125

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
        model.onLayout = { [weak self] in self?.layoutPins() }
        model.onHover = { [weak self] id, width in self?.hover(id, width: width) }
        model.onKeyboard = { [weak self] in self?.closePreview() }
    }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    /// Custom panel shortcuts that aren't plain text-editing commands:
    /// ⌘P pin/unpin, ⌥↑ / ⌥↓ jump 5 rows. (Arrows/Return/Delete are handled
    /// by the search field's delegate; this monitor only claims these combos.)
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let code = event.keyCode
            self.model.keyboardInput()
            if code == 48, mods.isEmpty || mods == [.shift],
               self.model.pinnedCount > 0, !self.model.normalIndices.isEmpty,
               self.model.expandedItem == nil {
                self.model.switchList()
                return nil
            }
            if mods == [.command], code == self.kP { self.model.togglePinSelected(); return nil }
            if mods == [.option],  code == self.kDown { self.model.jump(5);  return nil }
            if mods == [.option],  code == self.kUp   { self.model.jump(-5); return nil }
            return event
        }
    }

    func show() {
        let panel = panel ?? makePanel()
        self.panel = panel

        // Center on the screen that currently has the mouse / key focus.
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            model.panelHeight = min(visible.height, CGFloat(settings.windowHeight))
            panel.setContentSize(NSSize(width: HistoryMetrics(compact: settings.compactRows).width, height: model.panelHeight))
            let frame = panel.frame
            let origin = NSPoint(
                x: visible.midX - frame.width / 2,
                y: min(visible.maxY - frame.height, visible.midY - frame.height / 2 + visible.height * 0.08)
            )
            panel.setFrameOrigin(origin)
        }

        // The nonactivating panel can take keyboard focus for search while
        // leaving the editor active underneath.
        notice?.orderOut(nil)
        panel.makeKeyAndOrderFront(nil)
        layoutPins()
        installKeyMonitor()
        // Ask the search field to take focus (panel is reused across shows, so
        // first-responder isn't guaranteed to be restored on reopen).
        model.focusRequest += 1
    }

    func hide() {
        guard !hiding else { return }
        hiding = true
        defer { hiding = false }
        closePreview()
        pins.dismiss()
        panel?.orderOut(nil)
        model.releaseContent()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
    }

    func updateWindowHeight(_ height: Int) {
        guard let panel else { return }
        let height = min(CGFloat(min(max(height, 420), 800)), panel.screen?.visibleFrame.height ?? 800)
        model.panelHeight = height
        guard panel.frame.height != height else { return }

        var frame = panel.frame
        frame.origin.y += (frame.height - height) / 2
        frame.size.height = height
        panel.setFrame(frame, display: true, animate: panel.isVisible)
    }

    func windowDidMove(_ notification: Notification) {
        guard isVisible else { return }
        closePreview()
        layoutPins()
    }

    private func layoutPins() {
        guard !hiding, let panel, panel.isVisible, let screen = panel.screen?.visibleFrame else { return }
        guard model.expandedItem == nil,
              let frame = SideLayout.pins(main: panel.frame, screen: screen,
                                          count: model.pinnedCount, compact: settings.compactRows) else {
            pins.dismiss()
            return
        }
        if pins.isVisible {
            pins.setFrame(frame, display: true)
        } else {
            pins.display(PinnedHistory(model: model, settings: settings), frame: frame, parent: panel)
        }
    }

    private func closePreview() {
        pending?.cancel()
        pending = nil
        previewID = nil
        insidePreview = false
        if preview.isVisible { preview.dismiss() }
    }

    private func scheduleClose() {
        pending?.cancel()
        let job = DispatchWorkItem { [weak self] in
            guard let self, !self.insidePreview else { return }
            self.closePreview()
        }
        pending = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: job)
    }

    private func hover(_ id: Int64?, width: CGFloat) {
        guard let id else { scheduleClose(); return }
        if previewID == id && preview.isVisible { pending?.cancel(); return }
        closePreview()
        let job = DispatchWorkItem { [weak self] in
            guard let self, let panel = self.panel, panel.isVisible,
                  self.model.selectedID == id, self.model.expandedItem == nil,
                  let screen = panel.screen?.visibleFrame,
                  let row = self.model.preview(at: self.model.selection), row.id == id else { return }
            let panelWidth = row.pinned ? self.pins.frame.width : panel.frame.width
            let actualWidth = width > 0 ? width : panelWidth - (self.settings.compactRows ? 54 : 130)
            guard row.text?.count == 240 || HoverPreview.needed(row, width: actualWidth, compact: self.settings.compactRows),
                  let item = self.model.store?.item(id: id),
                  HoverPreview.needed(item, width: actualWidth, compact: self.settings.compactRows) else { return }
            let text = item.text ?? ""
            var image: NSImage?
            if item.kind == .image {
                if let data = self.model.store?.fullData(for: id),
                   let scaled = ImageUtil.thumbnail(from: data, maxPixel: 960) {
                    image = NSImage(data: scaled)
                } else if let thumb = item.thumb { image = NSImage(data: thumb) }
                guard image != nil else { return }
            }
            let limit = min(panel.frame.height, 480)
            var frame = SideLayout.preview(main: panel.frame, screen: screen,
                pins: self.pins.isVisible ? self.pins.frame : nil, y: NSEvent.mouseLocation.y, height: limit)
            let height: CGFloat
            if let image {
                height = (frame.width - 20) * image.size.height / max(1, image.size.width) + 20
            } else {
                let lines = (String(text.prefix(1800)) as NSString).boundingRect(
                    with: NSSize(width: frame.width - 30, height: limit),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: NSFont.systemFont(ofSize: 13)]).height
                height = ceil(lines * 1.22) + 32
            }
            frame = SideLayout.preview(main: panel.frame, screen: screen,
                pins: self.pins.isVisible ? self.pins.frame : nil, y: NSEvent.mouseLocation.y,
                height: min(limit, max(76, height)))
            self.previewID = id
            let view = HoverPreview(text: text, image: image) { [weak self] inside in
                guard let self, self.previewID == id else { return }
                self.insidePreview = inside
                if inside { self.pending?.cancel() } else { self.scheduleClose() }
            }
            self.preview.display(view, frame: frame, parent: panel)
        }
        pending = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: job)
    }

    func showNotice(_ message: String) {
        notice?.orderOut(nil)
        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.sizeToFit()
        let rect = NSRect(x: 0, y: 0, width: label.frame.width + 32, height: label.frame.height + 20)
        let popup = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        popup.level = .popUpMenu
        popup.hidesOnDeactivate = false
        popup.ignoresMouseEvents = true
        popup.isOpaque = false
        popup.backgroundColor = .clear
        let backdrop = NSVisualEffectView(frame: rect)
        backdrop.material = .hudWindow
        backdrop.state = .active
        backdrop.wantsLayer = true
        backdrop.layer?.cornerRadius = 10
        backdrop.layer?.masksToBounds = true
        label.setFrameOrigin(NSPoint(x: 16, y: 10))
        backdrop.addSubview(label)
        popup.contentView = backdrop
        popup.center()
        popup.orderFrontRegardless()
        notice = popup
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak popup] in popup?.orderOut(nil) }
    }

    private func makePanel() -> KeyablePanel {
        // Borderless so there's no title-bar gap; the SwiftUI view supplies its
        // own rounded background and the window draws the shadow underneath.
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: HistoryMetrics(compact: settings.compactRows).width, height: CGFloat(settings.windowHeight)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.acceptsMouseMovedEvents = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.delegate = self

        let host = NSHostingView(rootView: HistoryView(model: model, settings: settings))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: panel.frame.size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        return panel
    }

    // Dismiss when the user clicks away / focus leaves the panel.
    func windowDidResignKey(_ notification: Notification) {
        hide()
    }
}
