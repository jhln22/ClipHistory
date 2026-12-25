import SwiftUI
import AppKit

/// The searchable clipboard-history list shown in the floating panel.
/// Type to filter, ↑/↓ to move, → to expand full content (← / Esc to go back),
/// ⌘⌫ to delete the selection, Return to paste, Esc to dismiss, click to paste.
struct HistoryView: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            if model.needsPermission {
                HStack {
                    Label("自动粘贴需要辅助功能权限，当前只能复制。", systemImage: "exclamationmark.triangle")
                    Spacer()
                    Button("打开系统设置") {
                        model.onClose()
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
                .font(.callout)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
            Divider()
            if let expanded = model.expandedItem {
                DetailView(item: expanded, model: model)
            } else {
                ClipList(model: model, settings: settings, pinned: false)
            }
        }
        .frame(width: HistoryMetrics(compact: settings.compactRows).width, height: model.panelHeight)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            SearchField(
                text: $model.query,
                focusToken: model.focusRequest,
                isExpanded: model.expandedItem != nil,
                onMoveDown: { model.move(1) },
                onMoveUp: { model.move(-1) },
                onMoveRight: { model.expandSelected() },
                onMoveLeft: { model.collapse() },
                onDeleteEntry: { model.deleteSelected() },
                onSubmit: { model.pickSelected() },
                onCancel: { model.onClose() }
            )
            Button(action: model.onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
    }

}

struct PinnedHistory: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var settings: AppSettings
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "pin.fill").foregroundStyle(.orange)
                Text("置顶").font(.headline)
                Text(String(model.pinnedCount)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Text("⇥").foregroundStyle(.secondary).help("Tab 切换列表")
            }
            .padding(.horizontal, 14).frame(height: 48)
            Divider()
            ClipList(model: model, settings: settings, pinned: true)
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct ClipList: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var settings: AppSettings
    let pinned: Bool
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: HistoryMetrics(compact: settings.compactRows).gap) {
                    let items = model.ids
                    let indices = pinned ? model.pinnedIndices : model.normalIndices
                    if indices.isEmpty {
                        Text(model.failed ? "读取历史失败，请重试" : model.loading ? "搜索中…" : model.pinnedCount > 0 ? "匹配的记录都在左侧置顶栏" : model.query.isEmpty ? "暂无历史记录" : "没有匹配的记录")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 48)
                    } else {
                        let selected = model.selectedID
                        let compact = settings.compactRows
                        let retry = model.previewRetry
                        ForEach(items[indices], id: \.self) { id in
                            HistoryEntry(model: model, id: id, selected: id == selected, compact: compact, retry: retry)
                                .id(id)
                        }
                    }
                }
                .padding(6)
            }
            .onChange(of: model.navigationRequest) { _, _ in
                guard !model.mouseSelection, let id = model.selectedID,
                      pinned == model.pinnedIndices.contains(model.selection) else { return }
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }
}

private struct HistoryEntry: View {
    // The parent observes the list. A shifted index does not change this row's content.
    let model: PanelModel
    let id: Int64
    let selected: Bool
    let compact: Bool
    let retry: Int

    var body: some View {
        if let index = model.ids.firstIndex(of: id), let item = model.preview(at: index), item.id == id {
            HStack(spacing: 0) {
                RowView(item: item, selected: selected, compact: compact, measure: { model.widths[id] = $0 })
                    .contentShape(Rectangle())
                    .onTapGesture { model.pick(id: id) }
                if item.pinned {
                    Button {
                        model.unpin(item)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: compact ? 28 : 32, height: HistoryMetrics(compact: compact).rowHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("取消置顶")
                    .accessibilityLabel("取消置顶")
                    .accessibilityIdentifier("unpin-\(id)")
                }
            }
                .onContinuousHover { phase in
                    switch phase {
                    case .active: model.hover(id, width: model.widths[id] ?? 0)
                    case .ended: model.leave(id)
                    }
                }
                .onDisappear { model.leave(id) }
                .contextMenu {
                    Button(item.pinned ? "取消置顶" : "置顶") { model.togglePin(item) }
                }
        } else {
            Button("重新加载记录") { model.retryPreviews() }
        }
    }
}

private struct RowView: View {
    let item: ClipItem
    let selected: Bool
    let compact: Bool

    let measure: (CGFloat) -> Void
    private var thumbnailSize: CGFloat { compact ? 16 : 28 }

    private var rowText: String {
        let value = item.preview
        if compact && item.kind == .file && (item.text?.count ?? 0) < 240 {
            let name = (value as NSString).lastPathComponent
            if !name.isEmpty { return name }
        }
        if compact && item.kind == .image { return "图片" }
        return value.isEmpty ? "(empty)" : value
    }

    var body: some View {
        HStack(spacing: compact ? 8 : 10) {
            thumbnail.frame(width: thumbnailSize, height: thumbnailSize)
            Text(verbatim: rowText)
                .lineLimit(1)
                .truncationMode(compact && item.kind == .file ? .middle : .tail)
                .font(.system(size: compact ? 12 : 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GeometryReader { geo in
                    Color.clear.onAppear { measure(geo.size.width) }
                        .onChange(of: geo.size.width) { _, width in measure(width) }
                })
            if !compact {
                HStack(spacing: 6) {
                    if item.pinned {
                        Image(systemName: "pin.fill").foregroundStyle(selected ? Color.white : Color.orange)
                    }
                    Text(label)
                    Image(systemName: "chevron.right")
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(selected ? Color.white.opacity(0.85) : Color.secondary)
            } else if item.text?.contains(where: \.isNewline) == true {
                Image(systemName: "return").font(.system(size: 10)).foregroundStyle(.secondary)
                    .accessibilityLabel("多行内容")
            }
        }
        .padding(.horizontal, compact ? 9 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: HistoryMetrics(compact: compact).rowHeight)
        .background(
            RoundedRectangle(cornerRadius: compact ? 6 : 7, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(compact ? 0.15 : 0.85) : Color.clear)
        )
        .overlay(alignment: .leading) {
            if compact && selected {
                Capsule().fill(Color.accentColor).frame(width: 2, height: 12).padding(.leading, 3)
            }
        }
        .foregroundStyle(selected && !compact ? Color.white : Color.primary)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let thumb = item.thumb, let nsImage = NSImage(data: thumb) {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: thumbnailSize, height: thumbnailSize)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else {
            Image(systemName: symbol)
                .font(.system(size: compact ? 13 : 16))
                .foregroundStyle(selected ? (compact ? Color.accentColor : Color.white) : Color.secondary)
        }
    }

    private var symbol: String {
        switch item.kind {
        case .text:
            if compact {
                let line = item.preview
                if line.hasPrefix("https://") || line.hasPrefix("http://") { return "link" }
                if ["func ", "let ", "var ", "const ", "git ", "swift ", "import ", "def "].contains(where: line.hasPrefix) {
                    return "chevron.left.forwardslash.chevron.right"
                }
            }
            return "text.alignleft"
        case .file: return "doc"
        case .image: return "photo"
        }
    }

    private var label: String {
        switch item.kind {
        case .text: return "TEXT"
        case .file: return "FILE"
        case .image: return "IMAGE"
        }
    }
}

/// Full-content view shown when the user presses → on a selection.
/// ← or Esc returns to the list; Enter still pastes.
private struct DetailView: View {
    let item: ClipItem
    @ObservedObject var model: PanelModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                Text("Back")
                Spacer()
                Text("← / Esc · Enter to paste")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            Divider()

            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }

            Divider()
            HStack(spacing: 10) {
                Button {
                    model.togglePin(item)
                } label: {
                    Label(item.pinned ? "Unpin" : "Pin",
                          systemImage: item.pinned ? "pin.slash" : "pin")
                }
                .buttonStyle(.bordered)

                if let link = item.link {
                    Button {
                        NSWorkspace.shared.open(link)
                        model.onClose()
                    } label: {
                        Label("Open Link", systemImage: "safari")
                    }
                    .buttonStyle(.borderedProminent)
                    Text(link.absoluteString)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
                Text("⌘P")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .controlSize(.regular)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private var content: some View {
        if item.kind == .image, let thumb = item.thumb, let nsImage = NSImage(data: thumb) {
            Image(nsImage: nsImage)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
        } else {
            Text(item.text ?? "")
                .font(.system(size: 13, design: item.kind == .file ? .monospaced : .default))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
