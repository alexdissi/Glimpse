import GlimpseCore
import SwiftUI

struct CleanupView: View {
    @Environment(AppModel.self) private var app
    @State private var duplicates: [[Shot]] = []
    @State private var stale: [Shot] = []
    @State private var selected: Set<Int64> = []
    @State private var loading = true

    private var allCandidates: [Shot] { duplicates.flatMap { $0 } + stale }
    private var selectedShots: [Shot] {
        var seen = Set<Int64>()
        return allCandidates.filter { selected.contains($0.id) && seen.insert($0.id).inserted }
    }
    private var selectedBytes: Int64 { selectedShots.reduce(0) { $0 + FileOps.size(of: $1.url) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                } else if duplicates.isEmpty && stale.isEmpty {
                    ContentUnavailableView("All tidy", systemImage: "checkmark.seal", description: Text("No duplicates and nothing forgotten. Nice."))
                        .padding(.top, 40)
                } else {
                    if !duplicates.isEmpty { duplicatesSection }
                    if !stale.isEmpty { staleSection }
                }
            }
            .padding(24)
        }
        .task(id: app.revision) { await load() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Clean Up").font(.system(size: 22, weight: .bold))
                Text("Duplicates and screenshots you never opened in a month.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !selected.isEmpty {
                Button {
                    let shots = selectedShots
                    selected = []
                    Task { await app.trash(shots) }
                } label: {
                    Label("Move \(selected.count) to Trash · \(ByteCountFormatter.string(fromByteCount: selectedBytes, countStyle: .file))", systemImage: "trash")
                }
                .buttonStyle(.primaryPill)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: selected.isEmpty)
    }

    private var duplicatesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Duplicates", detail: "\(duplicates.count) groups · the newest of each is kept")
            ForEach(duplicates, id: \.first?.id) { group in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(group) { shot in tile(shot) }
                    }
                    .padding(2)
                }
                .padding(12)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private var staleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("Never opened", detail: "\(stale.count) older than 30 days")
                Spacer()
                Button(stale.allSatisfy { selected.contains($0.id) } ? "Deselect All" : "Select All") {
                    if stale.allSatisfy({ selected.contains($0.id) }) {
                        selected.subtract(stale.map(\.id))
                    } else {
                        selected.formUnion(stale.map(\.id))
                    }
                }
                .buttonStyle(.glass)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 12)], spacing: 12) {
                ForEach(stale) { tile($0) }
            }
        }
    }

    private func sectionTitle(_ title: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 15, weight: .semibold))
            Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private func tile(_ shot: Shot) -> some View {
        let isSelected = selected.contains(shot.id)
        return VStack(alignment: .leading, spacing: 5) {
            ThumbnailView(url: shot.url, maxPixel: 360)
                .frame(width: 160, height: 104)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(isSelected ? Color.red : .primary.opacity(0.08), lineWidth: isSelected ? 2.5 : 1))
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "trash.circle.fill" : "circle")
                        .font(.system(size: 18))
                        .foregroundStyle(isSelected ? .red : .secondary)
                        .background(Circle().fill(.background).padding(2))
                        .padding(6)
                }
                .opacity(isSelected ? 0.75 : 1)
            Text(shot.name).font(.system(size: 11, weight: .medium)).lineLimit(1).truncationMode(.middle)
            Text(shot.created.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 10.5)).foregroundStyle(.secondary)
        }
        .frame(width: 160)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.snappy(duration: 0.15)) {
                if isSelected { selected.remove(shot.id) } else { selected.insert(shot.id) }
            }
        }
    }

    private func load() async {
        guard let store = app.store, let all = try? await store.all() else { return }
        let groups = await Task.detached(priority: .userInitiated) { ImageHash.duplicateGroups(all) }.value
        let cutoff = Date().addingTimeInterval(-30 * 86_400)
        let duplicateIDs = Set(groups.flatMap { $0.map(\.id) })
        duplicates = groups
        stale = all.filter { !$0.opened && $0.created < cutoff && !duplicateIDs.contains($0.id) }
        if loading {
            selected = Set(groups.flatMap { $0.dropFirst().map(\.id) })
        } else {
            selected.formIntersection(Set(all.map(\.id)))
        }
        loading = false
    }
}
