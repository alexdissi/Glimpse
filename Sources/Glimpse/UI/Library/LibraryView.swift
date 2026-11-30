import AppKit
import GlimpseCore
import QuickLook
import SwiftUI

struct LibraryView: View {
    @Bindable var library: LibraryModel
    @Environment(AppModel.self) private var app

    private var scopeBinding: Binding<LibraryScope?> {
        Binding(get: { library.scope }, set: { if let value = $0 { library.scope = value } })
    }

    var body: some View {
        NavigationSplitView {
            List(selection: scopeBinding) {
                Section("Library") {
                    Label("All Screenshots", systemImage: "photo.on.rectangle.angled")
                        .badge(app.total)
                        .tag(LibraryScope.all)
                    Label("Today", systemImage: "sun.max").tag(LibraryScope.today)
                    Label("This Week", systemImage: "calendar").tag(LibraryScope.week)
                    Label("Scrolling Captures", systemImage: "arrow.up.and.down.text.horizontal").tag(LibraryScope.scrolling)
                }
                if !library.apps.isEmpty {
                    Section("Apps") {
                        ForEach(library.apps) { entry in
                            Label {
                                Text(entry.app)
                            } icon: {
                                AppIconView(bundleID: entry.bundleID)
                            }
                            .badge(entry.count)
                            .tag(LibraryScope.app(entry.app))
                        }
                    }
                }
                Section("Tools") {
                    Label("Clean Up", systemImage: "sparkles.rectangle.stack").tag(LibraryScope.cleanup)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            Group {
                if library.scope == .cleanup {
                    CleanupView()
                } else {
                    ShotGrid(library: library)
                }
            }
            .inspector(isPresented: $library.inspectorShown) {
                InspectorPane(library: library)
                    .inspectorColumnWidth(min: 290, ideal: 330, max: 440)
            }
        }
        .searchable(text: $library.queryText, placement: .toolbar, prompt: "Search text, apps, sites or “yesterday”")
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Menu {
                    CaptureMenuItems()
                } label: {
                    Label("Capture", systemImage: "plus.viewfinder")
                }
                .help("New capture")
            }
            ToolbarItem {
                Slider(value: $library.tileSize, in: 150...340)
                    .frame(width: 110)
                    .help("Thumbnail size")
            }
            ToolbarItem {
                Button {
                    withAnimation(.snappy) { library.inspectorShown.toggle() }
                } label: {
                    Label("Inspector", systemImage: "sidebar.trailing")
                }
                .help("Show or hide details")
            }
        }
        .task { await library.load() }
        .onChange(of: app.revision) { library.reload() }
        .quickLookPreview($library.quickLookURL, in: library.shots.map(\.url))
        .navigationTitle("Glimpse")
    }
}

struct CaptureMenuItems: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button("Capture Area", systemImage: "rectangle.dashed") { app.captureArea() }
        Button("Capture Window", systemImage: "macwindow") { app.captureWindow() }
        Button("Capture Screen", systemImage: "display") { app.captureScreen() }
        Button("Scrolling Capture", systemImage: "arrow.up.and.down.text.horizontal") { app.captureScrolling() }
        Divider()
        Button("Self-Timer", systemImage: "timer") { app.captureWithTimer() }
        Button("Repeat Last Area", systemImage: "arrow.counterclockwise") { app.repeatLastArea() }
            .disabled(!app.canRepeatArea)
    }
}

struct AppIconView: View {
    let bundleID: String?

    @MainActor private static var cache: [String: NSImage] = [:]

    var body: some View {
        if let image = icon {
            Image(nsImage: image).resizable().frame(width: 16, height: 16)
        } else {
            Image(systemName: "app.dashed")
        }
    }

    private var icon: NSImage? {
        guard let bundleID else { return nil }
        if let cached = Self.cache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        Self.cache[bundleID] = image
        return image
    }
}

struct ShotGrid: View {
    @Bindable var library: LibraryModel
    @Environment(AppModel.self) private var app
    @FocusState private var focused: Bool

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: library.tileSize, maximum: library.tileSize * 1.5), spacing: 18, alignment: .top)]
    }

    var body: some View {
        Group {
            if library.loaded && library.shots.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 22, pinnedViews: [.sectionHeaders]) {
                            if library.query.hasText {
                                Section {
                                    ForEach(library.shots) { card($0) }
                                } header: {
                                    SectionHeader(title: "\(library.shots.count) results", detail: library.query.dateLabel)
                                }
                            } else {
                                ForEach(library.sections) { section in
                                    Section {
                                        ForEach(section.shots) { card($0) }
                                    } header: {
                                        SectionHeader(title: section.title, detail: "\(section.shots.count)")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 22)
                        .padding(.bottom, 24)
                        .animation(.snappy(duration: 0.25), value: library.shots.map(\.id))
                    }
                    .onChange(of: library.scrollTarget) { _, target in
                        guard let target else { return }
                        withAnimation(.snappy) { proxy.scrollTo(target, anchor: .center) }
                        library.scrollTarget = nil
                    }
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onDeleteCommand {
            let shots = library.selectedShots
            Task { await app.trash(shots) }
        }
        .onCommand(#selector(NSText.copy(_:))) {
            if let shot = library.focusedShot { app.copy(shot) }
        }
        .onCommand(#selector(NSResponder.selectAll(_:))) {
            library.selection = Set(library.shots.map(\.id))
        }
        .onKeyPress(.space) {
            library.toggleQuickLook()
            return .handled
        }
        .onKeyPress(.return) {
            if let shot = library.focusedShot { app.openEditor(shot) }
            return .handled
        }
        .onKeyPress(.leftArrow) { library.moveSelection(by: -1); return .handled }
        .onKeyPress(.rightArrow) { library.moveSelection(by: 1); return .handled }
    }

    private func card(_ shot: Shot) -> some View {
        ShotCard(shot: shot, selected: library.selection.contains(shot.id), query: library.query, tileSize: library.tileSize)
            .id(shot.id)
            .onTapGesture {
                focused = true
                library.click(shot)
            }
            .draggable(shot.url) {
                ThumbnailView(url: shot.url, maxPixel: 320)
                    .frame(width: 160, height: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .contextMenu {
                ShotActionsMenu(shots: library.selection.contains(shot.id) ? library.selectedShots : [shot])
            }
    }

    @ViewBuilder
    private var emptyState: some View {
        if library.query.isEmpty && library.scope == .all {
            ContentUnavailableView {
                Label("No screenshots yet", systemImage: "text.viewfinder")
            } description: {
                Text("Press ⇧⌘2 to capture an area. Glimpse names it, reads it and files it here.")
            } actions: {
                Button("Capture Area") { app.captureArea() }
                    .buttonStyle(.glassProminent)
            }
        } else if library.query.hasText {
            ContentUnavailableView.search(text: library.queryText)
        } else {
            ContentUnavailableView("Nothing here", systemImage: "photo.on.rectangle", description: Text("No screenshots match this view."))
        }
    }
}

struct SectionHeader: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 15, weight: .semibold))
            if let detail {
                Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar.opacity(0.0001))
        .background {
            Rectangle().fill(.background).mask(LinearGradient(colors: [.black, .black, .black.opacity(0)], startPoint: .top, endPoint: .bottom))
                .padding(.horizontal, -22)
        }
    }
}

struct ShotCard: View {
    let shot: Shot
    let selected: Bool
    let query: SearchQuery
    let tileSize: Double

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.quaternary.opacity(hovering ? 0.75 : 0.5))
                ThumbnailView(url: shot.url, maxPixel: Int(tileSize * 2.4))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .shadow(color: .black.opacity(0.14), radius: 3, y: 1)
                    .padding(10)
            }
            .frame(height: tileSize * 0.68)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.06), lineWidth: selected ? 2.5 : 1)
            }
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 4) {
                    if shot.source == .scroll { badge("arrow.up.and.down") }
                    if shot.sensitiveCount > 0 { badge("eye.slash") }
                }
                .padding(7)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(shot.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(meta)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if query.hasText, let snippet {
                    Text(snippet)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 3)
        }
        .contentShape(Rectangle())
        .scaleEffect(hovering && !selected ? 1.012 : 1)
        .animation(.snappy(duration: 0.18), value: hovering)
        .onHover { hovering = $0 }
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .bold))
            .frame(width: 22, height: 22)
            .glassEffect(.regular, in: Circle())
    }

    private var meta: String {
        let time = shot.created.formatted(date: .omitted, time: .shortened)
        return [shot.app, shot.host, time].compactMap { $0 }.joined(separator: " · ")
    }

    private var snippet: AttributedString? {
        guard let term = query.terms.first else { return nil }
        let text = shot.text.replacingOccurrences(of: "\n", with: " ")
        let folded = Fuzzy.fold(text)
        guard let range = folded.range(of: Fuzzy.fold(term)) else { return nil }
        let offset = folded.distance(from: folded.startIndex, to: range.lowerBound)
        let length = folded.distance(from: range.lowerBound, to: range.upperBound)
        guard offset + length <= text.count else { return nil }
        let start = text.index(text.startIndex, offsetBy: max(0, offset - 30))
        let matchStart = text.index(text.startIndex, offsetBy: offset)
        let matchEnd = text.index(matchStart, offsetBy: length)
        let end = text.index(matchEnd, offsetBy: min(60, text.distance(from: matchEnd, to: text.endIndex)))
        var result = AttributedString((start > text.startIndex ? "…" : "") + String(text[start..<matchStart]))
        var match = AttributedString(String(text[matchStart..<matchEnd]))
        match.foregroundColor = .primary
        match.font = .system(size: 11, weight: .semibold)
        result += match
        result += AttributedString(String(text[matchEnd..<end]))
        return result
    }
}

struct ShotActionsMenu: View {
    let shots: [Shot]
    @Environment(AppModel.self) private var app

    var body: some View {
        if let shot = shots.first, shots.count == 1 {
            Button("Copy", systemImage: "doc.on.doc") { app.copy(shot) }
            if shot.sensitiveCount > 0 {
                Button("Copy Without Hiding", systemImage: "eye") { app.copy(shot, safe: false) }
            }
            Button("Copy Text", systemImage: "text.quote") { app.copyText(shot) }
                .disabled(shot.text.isEmpty)
            Divider()
            Button("Mark Up", systemImage: "pencil.tip.crop.circle") { app.openEditor(shot) }
            Button("Beautify", systemImage: "wand.and.stars") { app.openBeautify(shot) }
            Button("Bug Report", systemImage: "ladybug") { app.openBugReport(shot) }
            Divider()
            Button("Open", systemImage: "arrow.up.forward.app") { app.open(shot) }
        }
        Button("Show in Finder", systemImage: "folder") { app.reveal(shots) }
        Divider()
        Button(shots.count > 1 ? "Move \(shots.count) to Trash" : "Move to Trash", systemImage: "trash", role: .destructive) {
            Task { await app.trash(shots) }
        }
    }
}
