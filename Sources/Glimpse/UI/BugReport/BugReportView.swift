import AppKit
import GlimpseCore
import SwiftUI

@MainActor
@Observable
final class BugReportModel {
    let shot: Shot
    var title = ""
    var body = ""
    var generating = false
    var notice: String?

    init(shot: Shot) {
        self.shot = shot
    }

    var report: BugReport { BugReport(title: title, body: body) }

    func prepare() async {
        let lines = shot.text.components(separatedBy: "\n")
        let system = "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
        let draft = BugReportBuilder.build(
            lines: lines, app: shot.app, host: shot.host, windowTitle: shot.windowTitle, created: shot.created, system: system
        )
        title = draft.title
        body = draft.body
        guard SmartNamer.isAvailable else { return }
        generating = true
        defer { generating = false }
        let errors = BugReportBuilder.errorLines(in: lines)
        guard let described = await SmartNamer.describeProblem(app: shot.app, errors: errors, text: shot.text) else { return }
        let improved = BugReportBuilder.build(
            lines: lines, app: shot.app, host: shot.host, windowTitle: shot.windowTitle, created: shot.created,
            system: system, summary: described.summary, suggestedTitle: described.title
        )
        if title == draft.title { title = improved.title }
        if body == draft.body { body = improved.body }
    }
}

struct BugReportView: View {
    @Bindable var model: BugReportModel
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 14) {
                ThumbnailView(url: model.shot.url, maxPixel: 900)
                    .aspectRatio(CGFloat(max(model.shot.width, 1)) / CGFloat(max(model.shot.height, 1)), contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.08)))
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                Text(model.shot.name).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
            }
            .padding(24)
            .frame(width: 300)
            .background(.quaternary.opacity(0.3))

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "ladybug.fill").foregroundStyle(.tint)
                    Text("Bug report").font(.system(size: 20, weight: .bold))
                    if model.generating {
                        ProgressView().controlSize(.small).padding(.leading, 6)
                        Text("Writing with Apple Intelligence…").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                TextField("Title", text: $model.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .semibold))
                    .padding(10)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                TextEditor(text: $model.body)
                    .font(.system(size: 12.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                HStack(spacing: 6) {
                    Image(systemName: "folder.badge.gearshape").foregroundStyle(.secondary)
                    TextField("GitHub repository (owner/name)", text: Bindable(app.prefs).githubRepository)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                }
                .padding(8)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                HStack(spacing: 8) {
                    Button("GitHub Issue", systemImage: "chevron.left.forwardslash.chevron.right") { sendToGitHub() }
                        .disabled(BugReportBuilder.githubURL(repository: app.prefs.githubRepository, report: model.report) == nil)
                    Button("Linear", systemImage: "square.stack.3d.up") { send(url: BugReportBuilder.linearURL(report: model.report)) }
                    Button("Slack", systemImage: "number") {
                        Clipboard.copy(text: BugReportBuilder.slackText(report: model.report))
                        model.notice = "Text copied. Paste it in Slack, then drag the screenshot in."
                    }
                    Spacer()
                    Button("Copy Markdown", systemImage: "doc.on.doc") {
                        Clipboard.copy(text: "# \(model.title)\n\n\(model.body)")
                        model.notice = "Markdown copied."
                    }
                    .buttonStyle(.glassProminent)
                }
                .buttonStyle(.glass)
                if let notice = model.notice {
                    Label(notice, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                }
            }
            .padding(24)
        }
        .animation(.snappy, value: model.notice)
        .task { await model.prepare() }
    }

    private func sendToGitHub() {
        send(url: BugReportBuilder.githubURL(repository: app.prefs.githubRepository, report: model.report))
    }

    private func send(url: URL?) {
        guard let url else { return }
        app.copy(model.shot)
        NSWorkspace.shared.open(url)
        model.notice = "Screenshot copied. Paste it into the issue with ⌘V."
    }
}
