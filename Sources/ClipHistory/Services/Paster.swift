import AppKit
import Carbon.HIToolbox

/// Remember the destination before our search field takes keyboard focus.
struct PasteTarget {
    let app: NSRunningApplication
    private let window: AXUIElement?
    private let field: AXUIElement?

    init?() {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app != .current, !app.isTerminated else { return nil }
        self.app = app
        let trusted = AXIsProcessTrusted()
        window = trusted ? Self.focus(app.processIdentifier, kAXFocusedWindowAttribute) : nil
        field = trusted ? Self.focus(app.processIdentifier, kAXFocusedUIElementAttribute) : nil
    }

    // Some apps don't expose their windows. In that case use process identity.
    func matchesWindow() -> Bool {
        if let window {
            guard let current = Self.focus(app.processIdentifier, kAXFocusedWindowAttribute),
                  CFEqual(current, window) else { return false }
        }
        if let field {
            guard let current = Self.focus(app.processIdentifier, kAXFocusedUIElementAttribute),
                  CFEqual(current, field) else { return false }
        }
        return true
    }

    private static func focus(_ pid: pid_t, _ attribute: String) -> AXUIElement? {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.06)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, attribute as CFString,
                                            &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}

/// A pending paste is valid only for this selection, clipboard and destination.
struct PasteRequest {
    enum Action { case wait, send, cancel }
    let pid: pid_t
    let changeCount: Int
    let deadline: TimeInterval

    func action(frontmost: pid_t?, clipboard: Int, now: TimeInterval,
                targetAlive: Bool, ready: Bool) -> Action {
        guard targetAlive, clipboard == changeCount, now < deadline else { return .cancel }
        guard let frontmost, frontmost != getpid() else { return .wait }
        guard frontmost == pid else { return .cancel }
        return ready ? .send : .wait
    }
}

final class Paster {
    static var canPaste: Bool { CGPreflightPostEventAccess() }
    private var pending: Task<Void, Never>?

    func cancel() {
        pending?.cancel()
        pending = nil
    }

    func paste(into target: PasteTarget?, changeCount: Int, onFailure: @escaping (String) -> Void) {
        cancel()
        guard Self.canPaste else {
            onFailure("已复制。请在系统设置中允许 ClipHistory 使用辅助功能。")
            return
        }
        let fallback = "已复制，未能返回原窗口。请按 ⌘V 粘贴。"
        guard let target, !target.app.isTerminated else { onFailure(fallback); return }
        let request = PasteRequest(pid: target.app.processIdentifier, changeCount: changeCount,
                                   deadline: ProcessInfo.processInfo.systemUptime + 0.8)
        // A nonactivating panel normally leaves the target active. Never take
        // focus back from an unrelated app the user has just switched to.
        if NSWorkspace.shared.frontmostApplication == .current {
            target.app.activate()
        }
        pending = Task { @MainActor in
            while !Task.isCancelled {
                // Let AppKit release the panel's keyboard focus after orderOut.
                do { try await Task.sleep(for: .milliseconds(35)) } catch { return }
                let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
                let ready = front == request.pid && !target.app.isTerminated
                    && !NSEvent.modifierFlags.contains(.shift)
                    && target.matchesWindow()
                let count = NSPasteboard.general.changeCount
                guard count == changeCount else { return }
                switch request.action(frontmost: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                      clipboard: count, now: ProcessInfo.processInfo.systemUptime,
                                      targetAlive: !target.app.isTerminated, ready: ready) {
                case .wait: continue
                case .cancel: onFailure(fallback)
                case .send:
                    if !Self.sendPaste(to: request.pid) { onFailure("已复制，请按 ⌘V 粘贴。") }
                }
                return
            }
        }
    }

    private static func sendPaste(to pid: pid_t) -> Bool {
        let source = CGEventSource(stateID: .privateState)
        let key = CGKeyCode(kVK_ANSI_V)
        guard canPaste,
              let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(pid)
        up.postToPid(pid)
        return true
    }
}

extension ClipItem {
    /// Prepare the payload before replacing anything on the pasteboard.
    func write(to board: NSPasteboard, imageData: () -> Data?) -> Bool {
        switch kind {
        case .text:
            guard let text, !text.isEmpty else { return false }
            board.clearContents()
            return board.setString(text, forType: .string)
        case .image:
            guard let data = imageData(), !data.isEmpty else { return false }
            board.clearContents()
            return board.setData(data, forType: .png)
        case .file:
            let urls = (text ?? "").split(separator: "\n").map { URL(fileURLWithPath: String($0)) as NSURL }
            guard !urls.isEmpty else { return false }
            board.clearContents()
            return board.writeObjects(urls)
        }
    }
}
