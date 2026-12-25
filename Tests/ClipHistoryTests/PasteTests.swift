import AppKit
import Testing
import SQLite3
@testable import ClipHistory

@MainActor struct PasteTests {
    @Test func testOnlySendToReadyOriginalApp() {
        let pid = getpid() + 1
        let request = PasteRequest(pid: pid, changeCount: 7, deadline: 10)
        func action(_ front: pid_t?, count: Int = 7, now: Double = 9,
                    alive: Bool = true, ready: Bool = true) -> PasteRequest.Action {
            request.action(frontmost: front, clipboard: count, now: now, targetAlive: alive, ready: ready)
        }
        #expect(action(nil) == .wait)
        #expect(action(getpid()) == .wait)
        #expect(action(pid, ready: false) == .wait)
        #expect(action(pid) == .send)
        #expect(action(pid + 1) == .cancel)
        #expect(action(pid, count: 8) == .cancel)
        #expect(action(pid, alive: false) == .cancel)
        #expect(action(pid, now: 10) == .cancel)
    }

    @Test func testWriteToIsolatedPasteboard() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        func item(_ kind: ClipKind, _ text: String? = nil) -> ClipItem {
            ClipItem(id: 1, kind: kind, text: text, thumb: nil, createdAt: Date())
        }
        let text = "第一行\nHello 👋"
        #expect(item(.text, text).write(to: board) { nil })
        #expect(!item(.image).write(to: board) { nil })
        #expect(!item(.file, "").write(to: board) { nil })
        #expect(board.string(forType: .string) == text)
        let image = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1,
                                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                  isPlanar: false, colorSpaceName: .deviceRGB,
                                                  bytesPerRow: 0, bitsPerPixel: 0))
        image.setColor(NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1), atX: 0, y: 0)
        let bytes = try #require(image.representation(using: .png, properties: [:]))
        #expect(item(.image).write(to: board) { bytes })
        #expect(board.data(forType: .png) == bytes)
        #expect(item(.file, "/tmp/a b\n/tmp/测试").write(to: board) { nil })
        let urls = board.readObjects(forClasses: [NSURL.self]) as? [URL]
        #expect(urls?.map(\.path) == ["/tmp/a b", "/tmp/测试"])
    }

    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    @Test func testFullTextAndStableSelection() async throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = ClipboardStore(directory: dir)
        let model = PanelModel()
        model.store = db
        let value = String(repeating: "内容", count: 300) + "Tail检索"
        #expect(db.insert(kind: .text, text: value, blob: nil, thumb: nil))
        for i in 0..<52 { #expect(db.insert(kind: .text, text: "row \(i)", blob: nil, thumb: nil)) }
        model.refresh()
        model.move(52)
        let id = try #require(model.selectedID)
        #expect(model.preview(at: 52)?.text?.count == 240)
        #expect(db.insert(kind: .text, text: "other", blob: nil, thumb: nil))
        model.refresh()
        #expect(model.selectedID == id)
        var picks = [String]()
        model.onPick = { picks.append($0.text ?? "") }
        model.onDelete = { #expect($0.id == id) }
        model.deleteSelected()
        model.pickSelected()
        model.query = "obsolete"
        model.query = "tail检索"
        for _ in 0..<100 where model.loading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.ids == [id])
        model.pick(id: id)
        model.expandSelected()
        #expect(model.expandedItem?.text == value)
        model.pickSelected()
        #expect(db.delete(id: id))
        model.pickSelected()
        #expect(picks == [value,value,value])
        model.query = "row"
        model.releaseContent()
        try await Task.sleep(for: .milliseconds(120))
        #expect(model.ids.isEmpty && model.query.isEmpty && model.expandedItem == nil)
    }

    @Test func testLocksCapAndPins() throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = ClipboardStore(cap: 2, directory: dir)
        func add(_ value: String) -> Bool { db.insert(kind: .text, text: value, blob: nil, thumb: nil) }
        func all() -> [Int64]? { ClipboardStore.ids(at: db.databaseURL, query: "") }
        let value = "start\u{0}end"
        #expect(add(value))
        let id = try #require(all()?.first)
        #expect(db.item(id: id)?.text == value)
        #expect(db.setPinned(id: id, pinned: true))
        #expect(add("2") && add("3"))
        #expect(all()?.count == 3)
        #expect(db.setPinned(id: id, pinned: false))
        #expect(all()?.count == 2)
        #expect(db.setPinned(id: id, pinned: true))
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        #expect(sqlite3_open(db.databaseURL.path, &handle) == SQLITE_OK)
        #expect(sqlite3_exec(handle,"BEGIN IMMEDIATE",nil,nil,nil) == SQLITE_OK)
        #expect(!add(value))
        #expect(!db.clear(includingPinned: true))
        #expect(sqlite3_exec(handle,"ROLLBACK",nil,nil,nil) == SQLITE_OK)
        #expect(all()?.count == 2)
        #expect(db.clear(includingPinned: false))
        #expect(all() == [id])
        #expect(db.clear(includingPinned: true))
        #expect(all() == [])
    }

    @Test func testCaptureBeforeOverwriteAndExclusions() {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = ClipboardStore(directory: dir)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let settings = AppSettings()
        let saved = settings.excludedAppsText
        defer { settings.excludedAppsText = saved }
        settings.excludedAppsText = "private"
        var front = "private"
        let monitor = ClipboardMonitor(store: db, settings: settings, board: board, front: { front })
        func copy(_ string: String) {
            board.clearContents()
            board.setString(string, forType: .string)
        }
        copy("skip")
        front = "editor"
        monitor.poll()
        copy("include")
        monitor.poll()
        copy("our write")
        monitor.syncChangeCount()
        monitor.poll()
        copy("concealed")
        board.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        monitor.poll()
        let ids = ClipboardStore.ids(at: db.databaseURL, query: "") ?? []
        #expect(ids.count == 1)
        #expect(ids.first.flatMap { db.item(id: $0)?.text } == "include")
    }

    @Test func testPinnedNavigationAndHover() throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = ClipboardStore(directory: dir)
        let model = PanelModel()
        model.store = db
        #expect(db.insert(kind: .text, text: "favorite", blob: nil, thumb: nil))
        model.refresh(reset: true)
        let pin = try #require(model.selectedID)
        #expect(db.setPinned(id: pin, pinned: true))
        #expect(db.insert(kind: .text, text: "ordinary", blob: nil, thumb: nil))
        model.refresh(reset: true)
        #expect(model.pinnedIndices == 0..<1)
        #expect(model.normalIndices == 1..<2)
        #expect(model.selection == 1)
        model.hover(pin, width: 130, pointer: CGPoint(x: -12345, y: 42))
        #expect(model.selectedID == pin && model.mouseSelection)
        model.move(1)
        #expect(model.selection == 1 && !model.mouseSelection)
        model.switchList()
        #expect(model.selectedID == pin)
        #expect(db.setPinned(id: pin, pinned: false))
        model.refresh()
        #expect(model.pinnedIndices.isEmpty && model.normalIndices.count == 2)
        model.releaseContent()
        #expect(model.ids.isEmpty && model.pinnedCount == 0)
    }

    @Test func testSidePlacementAndTruncation() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let main = CGRect(x: 450, y: 150, width: 540, height: 600)
        #expect(SideLayout.pins(main: main, screen: screen, count: 0, compact: true) == nil)
        let pins = SideLayout.pins(main: main, screen: screen, count: 40, compact: true)
        #expect(pins?.maxX == 442 && pins?.height == 600)
        let right = SideLayout.preview(main: main, screen: screen, pins: pins, y: 895, height: 340)
        #expect(right.minX == 998 && screen.contains(right))
        let nearEdge = main.offsetBy(dx: 430, dy: 0)
        let left = SideLayout.preview(main: nearEdge, screen: screen, pins: nil, y: 0, height: 200)
        #expect(left.maxX < nearEdge.minX && screen.contains(left))
        func needed(_ text: String, _ width: CGFloat) -> Bool {
            let row = ClipItem(id: 1, kind: .text, text: text, thumb: nil, createdAt: Date())
            return HoverPreview.needed(row, width: width, compact: true)
        }
        #expect(!needed("短文本", 200))
        #expect(needed("一行\n两行", 200))
        #expect(needed("文本显示不完整", 30))
    }

    @Test func testCompactSpacingWithoutShrinkingRows() throws {
        let compact = HistoryMetrics(compact: true)
        #expect(compact.width == 500)
        #expect(compact.rowHeight == 28)
        #expect(compact.gap == 0)
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let main = CGRect(x: 470, y: 120, width: 500, height: 640)
        func height(_ count: Int, compact: Bool) throws -> CGFloat {
            try #require(SideLayout.pins(main: main, screen: screen, count: count, compact: compact)).height
        }
        let first = try height(1, compact: true)
        let ten = try height(10, compact: true)
        #expect(ten - first == CGFloat(252))
        #expect(HistoryMetrics(compact: false).gap == 2)
        #expect(HistoryMetrics(compact: false).width == 540)
    }

    @Test func quickUnpinKeepsRecordWithoutPasting() throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = ClipboardStore(directory: dir)
        let model = PanelModel()
        model.store = db
        #expect(db.insert(kind: .text, text: "saved", blob: nil, thumb: nil))
        model.refresh()
        let id = try #require(model.selectedID)
        #expect(db.setPinned(id: id, pinned: true))
        #expect(db.insert(kind: .text, text: "other", blob: nil, thumb: nil))
        model.refresh(reset: true)
        let pin = try #require(model.preview(at: 0))
        #expect(model.selectedID != pin.id)
        var actions = 0
        model.onPick = { _ in Issue.record("Unexpected paste") }
        model.onDelete = { _ in Issue.record("Unexpected delete") }
        model.onClose = { Issue.record("Unexpected dismissal") }
        model.onTogglePin = { item in
            actions += 1
            #expect(db.setPinned(id: item.id, pinned: !item.pinned))
        }
        model.unpin(pin)
        model.refresh()
        model.unpin(pin)
        #expect(actions == 1)
        #expect(model.pinnedCount == 0 && model.normalIndices.count == 2)
        #expect(db.item(id: id)?.text == "saved")
        #expect(db.item(id: id)?.pinned == false)
    }
}
