import SwiftUI

final class PanelModel: ObservableObject {
    @Published private(set) var ids: [Int64] = []
    @Published private(set) var pinnedCount = 0
    @Published var panelHeight: CGFloat = 598
    var widths: [Int64: CGFloat] = [:]
    var onLayout: () -> Void = {}
    var onHover: (Int64?, CGFloat) -> Void = { _, _ in }
    var onKeyboard: () -> Void = {}
    private(set) var mouseSelection = false
    private var lastPointer = NSEvent.mouseLocation
    private var hovered: Int64?

    var pinnedIndices: Range<Int> { 0..<min(pinnedCount, ids.count) }
    var normalIndices: Range<Int> { min(pinnedCount, ids.count)..<ids.count }

    func keyboardInput() {
        lastPointer = NSEvent.mouseLocation
        hovered = nil
        mouseSelection = false
        onKeyboard()
    }

    func hover(_ id: Int64, width: CGFloat, pointer: CGPoint = NSEvent.mouseLocation) {
        guard pointer != lastPointer, expandedItem == nil, let index = ids.firstIndex(of: id) else { return }
        lastPointer = pointer
        guard hovered != id else { return }
        hovered = id
        mouseSelection = true
        selection = index
        onHover(id, width)
    }

    func leave(_ id: Int64) {
        guard hovered == id else { return }
        hovered = nil
        onHover(nil, 0)
    }

    func switchList() {
        keyboardInput()
        guard expandedItem == nil, !pinnedIndices.isEmpty, !normalIndices.isEmpty else { return }
        navigate(to: pinnedIndices.contains(selection) ? normalIndices.lowerBound : 0)
    }

    @Published var query = "" {
        didSet { if !resetting && query != oldValue { refresh(reset: true) } }
    }
    @Published var selection = 0
    // Inserting a newer clip can change the index without a navigation gesture.
    @Published private(set) var navigationRequest = 0

    private func navigate(to index: Int) {
        guard selection != index else { return }
        selection = index
        navigationRequest &+= 1
    }

    @Published var needsPermission = false
    @Published var focusRequest = 0
    @Published var expandedItem: ClipItem? { didSet { onLayout() } }
    @Published var loading = false
    @Published var failed = false
    var store: ClipboardStore?
    var onPick: (ClipItem) -> Void = { _ in }
    var onClose: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var onDelete: (ClipItem) -> Void = { _ in }
    var onTogglePin: (ClipItem) -> Void = { _ in }
    var onMissing: () -> Void = {}

    private let searchQueue = DispatchQueue(label: "ClipHistory.search", qos: .userInitiated)
    private var search: BlockOperation?
    private var revision = 0
    private var pages: [Int: [Int64: ClipItem]] = [:]
    private let pageSize = 48

    @Published private(set) var previewRetry = 0

    func retryPreviews() {
        refresh()
        previewRetry &+= 1
    }

    func preview(at index: Int) -> ClipItem? {
        guard ids.indices.contains(index) else { return nil }
        let start = index / pageSize * pageSize
        if pages[start] == nil {
            guard let rows = store?.previews(ids[start..<min(start+pageSize, ids.count)]) else { return nil }
            pages = pages.filter { abs($0.key - start) <= pageSize }
            pages[start] = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        }
        return pages[start]?[ids[index]]
    }

    func refresh(reset: Bool = false) {
        guard let url = store?.databaseURL else { return }
        revision += 1
        let token = revision
        search?.cancel()
        search = nil
        if reset { keyboardInput(); pinnedCount = 0; ids = []; selection = 0; expandedItem = nil; pages.removeAll() }
        let term = query
        if term.isEmpty {
            apply(ClipboardStore.ids(at: url, query: term))
            return
        }
        loading = true
        let op = BlockOperation()
        op.addExecutionBlock { [weak op, weak self] in
            guard let op, !op.isCancelled else { return }
            let result = ClipboardStore.ids(at: url, query: term) { op.isCancelled }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.revision == token else { return }
                self.apply(result)
            }
        }
        search = op
        searchQueue.asyncAfter(deadline: .now() + 0.075) { op.start() }
    }

    private func apply(_ result: [Int64]?) {
        loading = false
        failed = result == nil
        let previous = selectedID
        let initiallyEmpty = ids.isEmpty
        pages.removeAll()
        let pins = store?.pinnedIDs() ?? []
        ids = result ?? []
        pinnedCount = ids.prefix { pins.contains($0) }.count
        if let hovered, !ids.contains(hovered) { keyboardInput() }
        selection = previous.flatMap { ids.firstIndex(of: $0) } ?? (initiallyEmpty ? (normalIndices.first ?? 0) : -1)
        onLayout()
        if let detail = expandedItem {
            expandedItem = ids.contains(detail.id) ? store?.item(id: detail.id) : nil
        }
    }

    private var resetting = false
    func releaseContent() {
        keyboardInput()
        pinnedCount = 0
        widths.removeAll()
        resetting = true
        query = ""
        resetting = false
        revision += 1
        search?.cancel()
        search = nil
        pages.removeAll()
        expandedItem = nil
        ids = []
        selection = 0
        loading = false
    }

    var selectedID: Int64? {
        ids.indices.contains(selection) ? ids[selection] : nil
    }
    func move(_ delta: Int) {
        keyboardInput()
        guard !ids.isEmpty else { return }
        navigate(to: min(max(0, selection + delta), ids.count-1))
    }
    func jump(_ delta: Int) { move(delta) }
    func pick(id: Int64) {
        guard ids.contains(id), let item = store?.item(id: id) else { onMissing(); return }
        onPick(item)
    }
    func pickSelected() {
        if let id = expandedItem?.id ?? selectedID { pick(id: id) }
    }
    func expandSelected() {
        guard let id = selectedID else { return }
        expandedItem = store?.item(id: id)
        if expandedItem == nil { onMissing() }
    }
    func collapse() { expandedItem = nil }
    func togglePinSelected() {
        guard let id = expandedItem?.id ?? selectedID, let item = store?.item(id: id) else { return }
        togglePin(item)
    }
    func unpin(_ item: ClipItem) {
        guard item.pinned, let index = ids.firstIndex(of: item.id), pinnedIndices.contains(index) else { return }
        keyboardInput()
        onTogglePin(item)
    }

    func togglePin(_ item: ClipItem) { onTogglePin(item) }
    func deleteSelected() {
        guard let id = selectedID, let item = store?.item(id: id) else { return }
        onDelete(item)
    }
}
