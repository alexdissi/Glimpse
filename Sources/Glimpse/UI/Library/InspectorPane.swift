import AppKit
import GlimpseCore
import SwiftUI

struct InspectorPane: View {
    @Bindable var library: LibraryModel
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            if library.selection.count > 1 {
                MultiSelectionSummary(shots: library.selectedShots)
            } else if let shot = library.focusedShot {
                ShotInspector(shot: shot, query: library.query, quickLook: { library.toggleQuickLook() })
                    .id(shot.id)
            } else {
                ContentUnavailableView("No Selection", systemImage: "photo", description: Text("Select a screenshot to see what's in it."))
            }
        }
    }
}

struct ShotInspector: View {
    let shot: Shot
    let query: SearchQuery
    let quickLook: () -> Void

    @Environment(AppModel.self) private var app
    @State private var boxes: ShotBoxes = .empty
    @State private var name = ""
    @State private var showAllText = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                preview
                nameField
                details
                actions
                if shot.sensitiveCount > 0 { privacyNote }
                if !shot.text.isEmpty { textSection }
            }
            .padding(18)
        }
        .task(id: shot.id) {
            name = shot.name
            boxes = (try? await app.store?.boxes(id: shot.id)) ?? .empty
        }
    }

    private var preview: some View {
        ThumbnailView(url: shot.url, maxPixel: 900, revision: app.revision)
            .aspectRatio(CGFloat(max(shot.width, 1)) / CGFloat(max(shot.height, 1)), contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    ForEach(Array(matches.enumerated()), id: \.offset) { _, rect in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.yellow.opacity(0.35))
                            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.yellow, lineWidth: 1))
                            .frame(width: rect.width * geometry.size.width + 4, height: rect.height * geometry.size.height + 2)
                            .position(x: rect.midX * geometry.size.width, y: rect.midY * geometry.size.height)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            .frame(maxHeight: 280)
            .frame(maxWidth: .infinity)
            .onTapGesture(perform: quickLook)
            .help("Quick Look (Space)")
    }

    private var matches: [CGRect] {
        guard query.hasText else { return [] }
        return boxes.words.filter { word in
            query.terms.contains { term in term.count >= 2 && Fuzzy.matches(term: term, in: word.text) }
        }.map(\.rect)
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Name", text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .onSubmit {
                    let target = name
                    Task { _ = await app.rename(shot, to: target) }
                }
            Text(".\(shot.url.pathExtension) · \(Paths.displayName(of: shot.url.deletingLastPathComponent()))")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private var details: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 7) {
            if let app = shot.app { row("App", app) }
            if let host = shot.host { row("Site", host) }
            if let title = shot.windowTitle { row("Window", title) }
            row("Size", "\(shot.width) × \(shot.height)")
            row("Taken", shot.created.formatted(date: .abbreviated, time: .shortened))
        }
        .font(.system(size: 12))
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            Text(value).lineLimit(2).textSelection(.enabled)
        }
    }

    private var actions: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ActionTile(title: "Copy", symbol: "doc.on.doc") { app.copy(shot) }
            ActionTile(title: "Mark Up", symbol: "pencil.tip.crop.circle") { app.openEditor(shot) }
            ActionTile(title: "Beautify", symbol: "wand.and.stars") { app.openBeautify(shot) }
            ActionTile(title: "Bug Report", symbol: "ladybug") { app.openBugReport(shot) }
            ActionTile(title: "Finder", symbol: "folder") { app.reveal([shot]) }
            ActionTile(title: "Trash", symbol: "trash", role: .destructive) { Task { await app.trash([shot]) } }
        }
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "eye.slash.fill")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(shot.sensitiveCount) private \(shot.sensitiveCount == 1 ? "item" : "items") found")
                    .font(.system(size: 12, weight: .semibold))
                Text(app.prefs.safeCopy ? "Emails, keys and card numbers are blurred when you copy." : "Safe copy is off. Turn it on in Settings to blur them.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                if app.prefs.safeCopy {
                    Button("Copy without hiding") { app.copy(shot, safe: false) }
                        .buttonStyle(.link)
                        .font(.system(size: 11.5))
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var textSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Text").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Button("Copy Text") { app.copyText(shot) }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11.5))
            }
            Text(shot.text)
                .font(.system(size: 12))
                .lineSpacing(2)
                .textSelection(.enabled)
                .lineLimit(showAllText ? nil : 14)
                .frame(maxWidth: .infinity, alignment: .leading)
            if shot.text.split(separator: "\n").count > 14 {
                Button(showAllText ? "Show less" : "Show all") { withAnimation { showAllText.toggle() } }
                    .buttonStyle(.link)
                    .font(.system(size: 11.5))
            }
        }
    }
}

struct ActionTile: View {
    let title: String
    let symbol: String
    var role: ButtonRole?
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(role: role, action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(height: 18)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(role == .destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(.quaternary.opacity(hovering ? 0.9 : 0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

struct MultiSelectionSummary: View {
    let shots: [Shot]
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                ForEach(Array(shots.prefix(3).enumerated()), id: \.element.id) { index, shot in
                    ThumbnailView(url: shot.url, maxPixel: 400)
                        .frame(width: 170, height: 115)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                        .rotationEffect(.degrees(Double(index - 1) * 6))
                        .offset(x: CGFloat(index - 1) * 14)
                }
            }
            .frame(height: 160)
            Text("\(shots.count) screenshots").font(.system(size: 16, weight: .semibold))
            Text(ByteCountFormatter.string(fromByteCount: shots.reduce(0) { $0 + FileOps.size(of: $1.url) }, countStyle: .file))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ActionTile(title: "Finder", symbol: "folder") { app.reveal(shots) }
                ActionTile(title: "Trash", symbol: "trash", role: .destructive) { Task { await app.trash(shots) } }
            }
            .frame(width: 220)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}
