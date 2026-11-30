import GlimpseCore
import SwiftUI

struct MenuPanel: View {
    @Environment(AppModel.self) private var app
    @State private var search = ""

    var body: some View {
        VStack(spacing: 14) {
            header
            searchField
            captureGrid
            if !app.recent.isEmpty { recentSection }
            footer
        }
        .padding(14)
        .frame(width: 340)
    }

    private var header: some View {
        HStack(spacing: 10) {
            AppIconImage(size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("Glimpse").font(.system(size: 14, weight: .semibold))
                Text(app.total == 1 ? "1 screenshot" : "\(app.total.formatted()) screenshots")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !app.hasPermission {
                Button {
                    app.showOnboarding()
                } label: {
                    Label("Allow capture", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.glass)
                .tint(.orange)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search inside your screenshots", text: $search)
                .textFieldStyle(.plain)
                .onSubmit {
                    app.openLibrary(query: search)
                    search = ""
                }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: Capsule())
    }

    private var captureGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            CaptureTile(title: "Area", symbol: "rectangle.dashed", shortcut: Shortcut.area.label) { app.captureArea() }
            CaptureTile(title: "Window", symbol: "macwindow", shortcut: "⌥⇧⌘2") { app.captureWindow() }
            CaptureTile(title: "Screen", symbol: "display", shortcut: Shortcut.screen.label) { app.captureScreen() }
            CaptureTile(title: "Scrolling", symbol: "arrow.up.and.down.text.horizontal", shortcut: Shortcut.scroll.label) { app.captureScrolling() }
            CaptureTile(title: "Timer", symbol: "timer", shortcut: "\(app.prefs.selfTimerSeconds)s") { app.captureWithTimer() }
            CaptureTile(title: "Repeat", symbol: "arrow.counterclockwise", shortcut: "last area") { app.repeatLastArea() }
                .disabled(!app.canRepeatArea)
                .opacity(app.canRepeatArea ? 1 : 0.45)
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Recent").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Button("Show All") { app.openLibrary() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.tint)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(app.recent.prefix(6)) { shot in RecentTile(shot: shot) }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            FooterButton(title: "Library", symbol: "rectangle.grid.2x2") { app.openLibrary() }
            FooterButton(title: "Settings", symbol: "gearshape") { app.openSettings() }
            Spacer()
            Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.tertiary)
                .monospacedDigit()
                .padding(.trailing, 4)
            FooterButton(title: "Quit", symbol: "power") { NSApp.terminate(nil) }
        }
    }
}

struct CaptureTile: View {
    let title: String
    let symbol: String
    let shortcut: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .medium))
                    .frame(height: 22)
                    .foregroundStyle(.primary)
                Text(title).font(.system(size: 11.5, weight: .semibold))
                Text(shortcut).font(.system(size: 9.5, weight: .medium)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .background(.primary.opacity(hovering ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
    }
}

struct RecentTile: View {
    let shot: Shot
    @Environment(AppModel.self) private var app
    @State private var hovering = false

    var body: some View {
        Button {
            app.openLibrary(selecting: shot)
        } label: {
            ThumbnailView(url: shot.url, maxPixel: 300, contentMode: .fill)
                .frame(height: 66)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(alignment: .bottom) {
                    if hovering {
                        Text(shot.name)
                            .font(.system(size: 9.5, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .frame(maxWidth: .infinity)
                            .background(.black.opacity(0.55))
                            .transition(.opacity)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(hovering ? 0.3 : 0.08)))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .draggable(shot.url)
        .contextMenu { ShotActionsMenu(shots: [shot]) }
        .help(shot.name)
    }
}

struct FooterButton: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.quaternary.opacity(hovering ? 0.8 : 0), in: Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
