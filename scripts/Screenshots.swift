import AppKit
import SwiftUI

// Render production SwiftUI views with a disposable store, without reading the pasteboard.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let db = ClipboardStore(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
let settings = AppSettings()
let model = PanelModel()
model.store = db
let note = """
Release checklist · 1.4

01   Run the test suite
02   Verify keyboard navigation
03   Check light and dark appearances
04   Package the disk image

Next review   •   Friday, 10:30
"""
for line in ["https://developer.apple.com/swift/", "swift test", "Design notes · June", "git status --short"] {
    db.insert(kind: .text, text: line, blob: nil, thumb: nil)
    _ = db.setPinned(id: ClipboardStore.ids(at: db.databaseURL, query: "")!.first { !db.pinnedIDs().contains($0) }!, pinned: true)
}
for line in ["Meeting notes · Product design", "https://swift.org/documentation/", note, "let palette = [.indigo, .mint, .orange]", "https://developer.apple.com/design/", "Project brief.pdf", "swift build -c release", "周五 10:30  ·  设计评审", "git diff --stat", "https://example.org/docs", "Welcome to ClipHistory", "Presentation.key", "import SwiftUI", "Roadmap · Q3", "https://github.com/", "Draft · Release notes", "swift package describe", "Weekend reading", "Agenda.md", "Next steps"].reversed() {
    db.insert(kind: line.hasSuffix(".pdf") || line.hasSuffix(".key") ? .file : .text, text: line, blob: nil, thumb: nil)
}
model.refresh(reset: true)
model.selection = model.pinnedCount + 2
model.panelHeight = 520
func shot<V: View>(_ name: String, _ w: CGFloat, _ h: CGFloat, _ view: V, dark: Bool = false) {
    let size = CGSize(width: w, height: h)
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.isReleasedWhenClosed = false
    window.alphaValue = 0
    window.ignoresMouseEvents = true
    let host = NSHostingView(rootView: view.frame(width: w, height: h))
    window.contentView = host
    window.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    host.layoutSubtreeIfNeeded()
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(w*2),pixelsHigh:Int(h*2),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    rep.size = size
    host.cacheDisplay(in: host.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/screenshots/\(name).png"))
    window.orderOut(nil)
}
let list = HistoryView(model: model, settings: settings)
let pins = PinnedHistory(model: model, settings: settings).frame(width: 266, height: 174)
let preview = HoverPreview(text: note, image: nil, inside: { _ in }).frame(width: 280, height: 186)
func scene<V: View>(_ content: V) -> some View {
    ZStack {
        LinearGradient(colors: [Color(red:0.32,green:0.38,blue:0.7),Color(red:0.51,green:0.74,blue:0.87),Color(red:0.66,green:0.83,blue:0.8)],startPoint:.topLeading,endPoint:.bottomTrailing)
        content.shadow(color: .black.opacity(0.21), radius: 12, y: 7)
    }
}
let group = HStack(alignment: .top, spacing: 10) { pins; list; preview.padding(.top, 82) }
shot("hero",1130,600,scene(group))
shot("dark-mode",1130,600,scene(group), dark:true)
shot("compact",560,580,scene(list))
shot("preview",850,580,scene(HStack(spacing:10) { list; preview }))
shot("settings",560,700,SettingsView(settings:settings,openLoginItems:{}))
shot("social",1280,640,scene(HStack(spacing:64) {
    VStack(spacing:12) {
        Image(nsImage:NSImage(contentsOfFile:"Resources/ClipHistory.png")!).resizable().frame(width:156,height:156)
        Text("ClipHistory").font(.system(size:56,weight:.bold))
        Text("Clipboard history for macOS").font(.title2)
        Text("⇧ ⌘ V").font(.title).padding(12)
    }.foregroundColor(.white)
    list
}))
