import AppKit

/// Polls `board.changeCount` (macOS has no clipboard-change
/// notification) and records new content into the store. ~0.4s cadence matches
/// what mainstream clipboard managers use — responsive without busy-spinning.
final class ClipboardMonitor {
    private let store: ClipboardStore
    private let settings: AppSettings
    private var timer: Timer?
    private var lastChangeCount: Int
    /// Called on the main thread after a new item is recorded, so the UI refreshes.
    var onChange: (() -> Void)?

    private let board: NSPasteboard
    private let front: () -> String?
    private var lastFront: String?
    private var observer: NSObjectProtocol?
    var onFailure: () -> Void = {}

    init(store: ClipboardStore, settings: AppSettings, board: NSPasteboard = .general,
         front: @escaping () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() }) {
        self.board = board
        self.front = front
        self.lastFront = front()
        self.store = store
        self.settings = settings
        self.lastChangeCount = board.changeCount
    }

    func start() {
        guard timer == nil else { return }
        // Ignore changes that happened while monitoring was paused.
        lastChangeCount = board.changeCount
        lastFront = front()
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.poll() }
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    func stop() {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
        timer?.invalidate()
        timer = nil
        lastChangeCount = board.changeCount
    }

    /// Tell the monitor "this pasteboard state is ours" so our own writes
    /// (placing an item back on the clipboard to paste it) aren't re-recorded.
    func syncChangeCount() {
        lastChangeCount = board.changeCount
    }

    @discardableResult
    func poll() -> Bool {
        let pb = board
        let previous = lastFront
        let current = front()
        lastFront = current
        let excluded = settings.excludedBundleIdentifiers
        let version = pb.changeCount
        guard version != lastChangeCount else { return true }
        let ambiguous = !excluded.isEmpty && (current == nil || previous == nil ||
            excluded.contains(current ?? "") || excluded.contains(previous ?? ""))
        lastChangeCount = version
        guard settings.monitoringEnabled, !ambiguous else { return true }
        guard let types = pb.types, !types.contains(.init("org.nspasteboard.ConcealedType")),
              !types.contains(.init("org.nspasteboard.TransientType")) else { return true }
        guard let captured = capture(pb), settings.shouldCapture(captured.kind) else { return pb.changeCount == version }
        guard pb.changeCount == version, excluded.isEmpty || front() == current else { return false }
        guard store.insert(kind: captured.kind, text: captured.text, blob: captured.blob, thumb: captured.thumb) else {
            lastChangeCount = version - 1
            onFailure()
            return false
        }
        onChange?()
        return true
    }

    /// Reads the highest-value representation present: files > image > text.
    private func capture(_ pb: NSPasteboard) -> (kind: ClipKind, text: String?, blob: Data?, thumb: Data?)? {
        // Files / Finder copies.
        if let urls = pb.readObjects(forClasses: [NSURL.self],
                                     options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            let paths = urls.map(\.path).joined(separator: "\n")
            return (.file, paths, nil, nil)
        }

        // Images (normalize TIFF/other to PNG).
        if !settings.captureImages, pb.types?.contains(where: { $0 == .png || $0 == .tiff }) == true { return nil }
        if settings.captureImages, let png = imageAsPNG(pb) {
            return (.image, nil, png, ImageUtil.thumbnail(from: png))
        }

        // Plain / rich text.
        if let s = pb.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return (.text, s, nil, nil)
        }

        return nil
    }

    private func imageAsPNG(_ pb: NSPasteboard) -> Data? {
        if let png = pb.data(forType: .png) { return png }
        if let tiff = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiff) {
            return rep.representation(using: .png, properties: [:])
        }
        return nil
    }
}
