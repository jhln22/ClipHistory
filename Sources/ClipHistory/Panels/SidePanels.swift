import AppKit
import SwiftUI

private final class SideHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// Child panels must never steal the search field or the destination app's focus.
final class SidePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isFloatingPanel = true
        level = .floating
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
    }

    func display<V: View>(_ view: V, frame: CGRect, parent: NSPanel) {
        let host = SideHost(rootView: view)
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        setFrame(frame, display: false)
        host.frame = CGRect(origin: .zero, size: frame.size)
        contentView = host
        if self.parent == nil { parent.addChildWindow(self, ordered: .above) }
        orderFront(nil)
    }

    func dismiss() {
        parent?.removeChildWindow(self)
        orderOut(nil)
        contentView = nil
    }
}

struct HistoryMetrics {
    let compact: Bool
    var width: CGFloat { compact ? 500 : 540 }
    var rowHeight: CGFloat { compact ? 28 : 40 }
    var gap: CGFloat { compact ? 0 : 2 }
}

enum SideLayout {
    static func pins(main: CGRect, screen: CGRect, count: Int, compact: Bool) -> CGRect? {
        guard count > 0 else { return nil }
        let metrics = HistoryMetrics(compact: compact)
        let height = min(main.height, 63 + CGFloat(count) * metrics.rowHeight + CGFloat(count - 1) * metrics.gap)
        let width = min(290, max(186, main.minX - screen.minX - 8))
        return CGRect(x: max(screen.minX, main.minX - 8 - width),
                      y: main.maxY - height, width: width, height: height)
    }

    static func preview(main: CGRect, screen: CGRect, pins: CGRect?, y: CGFloat,
                        height: CGFloat) -> CGRect {
        let right = screen.maxX - main.maxX - 8
        let leftEdge = pins?.minX ?? main.minX
        let left = leftEdge - screen.minX - 8
        let flip = right < 240 && left > right
        let width = min(376, max(200, flip ? left : right))
        let h = min(height, screen.height)
        return CGRect(x: flip ? max(screen.minX, leftEdge - 8 - width) : min(main.maxX + 8, screen.maxX - width),
                      y: min(max(screen.minY, y - h/2), screen.maxY - h), width: width, height: h)
    }
}

struct HoverPreview: View {
    let text: String
    let image: NSImage?
    let inside: (Bool) -> Void

    static func needed(_ item: ClipItem, width: CGFloat, compact: Bool) -> Bool {
        if compact && item.kind == .file { return true }
        guard item.kind != .image, let value = item.text else { return true }
        if value.contains(where: \.isNewline) || value.count > 240 { return true }
        let font = NSFont.systemFont(ofSize: compact ? 12 : 13)
        return (item.preview as NSString).size(withAttributes: [.font: font]).width > width + 1
    }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFit().padding(10)
            } else {
                ScrollView {
                    Text(verbatim: text)
                        .font(.system(size: 13))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onHover(perform: inside)
    }
}
