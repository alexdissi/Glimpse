import AppKit
import GlimpseCore
import SwiftUI

struct EditorView: View {
    @Bindable var document: EditorDocument
    @Environment(AppModel.self) private var app

    var body: some View {
        EditorCanvasRepresentable(document: document)
            .background(EditorBackdrop())
            .ignoresSafeArea(edges: .bottom)
            .overlay(alignment: .bottom) {
                VStack(spacing: 10) {
                    if let status = document.status {
                        Text(status)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(.primary.opacity(0.9)))
                            .transition(.opacity.combined(with: .offset(y: 6)))
                    }
                    EditorToolbar(document: document)
                }
                .padding(.bottom, 18)
            }
            .animation(.snappy, value: document.status)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        document.undo()
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(!document.canUndo)
                    Button {
                        document.redo()
                    } label: {
                        Label("Redo", systemImage: "arrow.uturn.forward")
                    }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!document.canRedo)
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        copy()
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .help("Copy the marked-up image (⇧⌘C)")
                    Button {
                        save()
                    } label: {
                        Label("Save", systemImage: "square.and.arrow.down")
                    }
                    .keyboardShortcut("s", modifiers: .command)
                    .help("Save over the original (⌘S)")
                }
            }
    }

    private func copy() {
        guard let image = document.render() else { return }
        Task {
            if app.prefs.safeCopy, document.shot.sensitiveCount > 0, let boxes = try? await app.store?.boxes(id: document.shot.id) {
                Clipboard.copy(image: Redactor.redact(image, boxes: boxes.sensitive))
            } else {
                Clipboard.copy(image: image)
            }
            document.flash("Copied")
        }
    }

    private func save() {
        guard let image = document.render() else { return }
        Task {
            if await app.saveEdited(document.shot, image: image) != nil {
                document.flash("Saved")
            }
        }
    }
}

struct EditorToolbar: View {
    @Bindable var document: EditorDocument

    var body: some View {
        HStack(spacing: 2) {
            ForEach(EditorTool.allCases) { tool in
                Button {
                    document.tool = tool
                } label: {
                    Image(systemName: tool.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 30, height: 30)
                        .foregroundStyle(document.tool == tool ? Color(nsColor: .windowBackgroundColor) : .primary)
                        .background(Circle().fill(document.tool == tool ? Color.primary.opacity(0.88) : .clear))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("\(tool.title) (\(String(tool.key).uppercased()))")
            }
            Divider().frame(height: 18).padding(.horizontal, 6)
            ColorRow(selection: $document.color)
            Divider().frame(height: 18).padding(.horizontal, 6)
            Menu {
                Picker("Thickness", selection: $document.weight) {
                    Text("Thin").tag(CGFloat(0.6))
                    Text("Regular").tag(CGFloat(1))
                    Text("Bold").tag(CGFloat(1.6))
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "lineweight").font(.system(size: 13, weight: .medium))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .frame(width: 30, height: 30)
            .help("Thickness")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: Capsule())
    }
}

struct ColorRow: View {
    @Binding var selection: NSColor

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(EditorDocument.palette.enumerated()), id: \.offset) { index, color in
                Button {
                    selection = color
                } label: {
                    Circle()
                        .fill(Color(nsColor: color))
                        .overlay(Circle().strokeBorder(.primary.opacity(0.2), lineWidth: 0.5))
                        .frame(width: 16, height: 16)
                        .padding(3)
                        .overlay(Circle().strokeBorder(selection == color ? Color.primary.opacity(0.75) : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .help("Color \(index + 1)")
            }
        }
        .padding(.horizontal, 6)
    }
}

struct EditorBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Rectangle().fill(scheme == .dark ? Color(white: 0.11) : Color(white: 0.93))
            Canvas { context, size in
                let spacing: CGFloat = 22
                for x in stride(from: spacing / 2, through: size.width, by: spacing) {
                    for y in stride(from: spacing / 2, through: size.height, by: spacing) {
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: .color(.primary.opacity(0.08)))
                    }
                }
            }
        }
    }
}
