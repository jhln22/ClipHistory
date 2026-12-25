import AppKit
import Testing
@testable import ClipHistory

@MainActor struct ScrollTests {
    @Test func refreshPreservesSelectionWithoutRequestingScroll() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = ClipboardStore(cap: 3, directory: dir)
        let model = PanelModel()
        model.store = db
        for text in ["oldest", "middle", "latest"] {
            try #require(db.insert(kind: .text, text: text, blob: nil, thumb: nil))
        }
        model.refresh(reset: true)
        let initial = model.navigationRequest
        model.move(1)
        #expect(model.navigationRequest == initial + 1)
        let selected = try #require(model.selectedID)
        #expect(model.preview(at: 1)?.text == "middle")
        try #require(db.insert(kind: .text, text: "new", blob: nil, thumb: nil))
        model.refresh()
        #expect(model.selection == 2 && model.selectedID == selected)
        #expect(model.preview(at: 2)?.id == selected)
        #expect(model.navigationRequest == initial + 1)

        try #require(db.setPinned(id: selected, pinned: true))
        model.refresh()
        #expect(model.preview(at: 0)?.pinned == true)
        #expect(model.navigationRequest == initial + 1)
        model.switchList()
        #expect(model.selection == 1 && model.navigationRequest == initial + 2)
        model.hover(selected, width: 100, pointer: CGPoint(x: -12345, y: 42))
        #expect(model.selectedID == selected && model.navigationRequest == initial + 2)
    }
}
