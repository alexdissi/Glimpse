import AppKit
import GlimpseCore
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, appearance, naming, storage, privacy, shortcuts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .naming: "Naming"
        case .storage: "Storage"
        case .privacy: "Privacy"
        case .shortcuts: "Shortcuts"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .naming: "character.cursor.ibeam"
        case .storage: "folder"
        case .privacy: "eye.slash"
        case .shortcuts: "command"
        }
    }
}

struct SettingsView: View {
    @State private var pane: SettingsPane? = .general

    var body: some View {
        NavigationSplitView {
            List(selection: $pane) {
                ForEach(SettingsPane.allCases) { pane in
                    Label(pane.title, systemImage: pane.symbol).tag(pane)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 10) {
                    AppIconImage(size: 28)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Glimpse").font(.system(size: 12.5, weight: .semibold))
                        Text(AppVersion.label)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 220)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch pane ?? .general {
                case .general: GeneralSettings()
                case .appearance: AppearanceSettings()
                case .naming: NamingSettingsView()
                case .storage: StorageSettings()
                case .privacy: PrivacySettings()
                case .shortcuts: ShortcutSettings()
                }
            }
        }
        .background(WindowTitle(title: (pane ?? .general).title))
        .frame(minWidth: 720, minHeight: 500)
    }
}

private struct WindowTitle: NSViewRepresentable {
    let title: String

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { view.window?.title = title }
    }
}

private struct AppearanceSettings: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.prefs
        Form {
            Section {
                AppIconPicker(selection: $prefs.appIcon, size: 54)
                    .padding(.vertical, 6)
            } header: {
                Text("App icon")
            } footer: {
                Text("Changes the icon in the Dock and the Finder. Classic is the default.")
            }
            Section {
                Toggle("Use the notch", isOn: $prefs.useNotch)
                    .disabled(NotchController.notchScreen == nil)
                    .onChange(of: prefs.useNotch) { app.notch.enable(prefs.useNotch) }
            } footer: {
                Text(NotchController.notchScreen == nil
                     ? "This Mac's screen has no notch. Glimpse uses the menu bar and the corner preview."
                     : "Point at the notch to capture, and see each new screenshot drop into it. Other screens keep the corner preview.")
            }
        }
        .formStyle(.grouped)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.prefs
        Form {
            Section("After a capture") {
                Toggle("Copy it to the clipboard", isOn: $prefs.copyAfterCapture)
                Toggle("Show a preview in the corner", isOn: $prefs.showPreview)
                Toggle("Play the shutter sound", isOn: $prefs.playSound)
            }
            Section("Capture") {
                Stepper(value: $prefs.selfTimerSeconds, in: 1...30) {
                    LabeledContent("Self-timer", value: "\(prefs.selfTimerSeconds) s")
                }
            }
            Section("System") {
                Toggle("Open Glimpse when you log in", isOn: $prefs.launchAtLogin)
                LabeledContent("Screen recording") {
                    if app.hasPermission {
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Allow…") { app.showOnboarding() }
                    }
                }
                LabeledContent("Welcome tour") {
                    Button("Show Again") { app.showOnboarding() }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct NamingSettingsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.prefs
        Form {
            Section {
                Picker("Style", selection: $prefs.namingStyle) {
                    ForEach(NamingStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if prefs.namingStyle == .template {
                    TextField("Template", text: $prefs.template)
                    Text("Use {name}, {app}, {date} and {time}.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Example") {
                    Text(NamingExample.fileName(style: prefs.namingStyle, template: prefs.template))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("File names")
            }
            Section {
                Toggle("Smart names with Apple Intelligence", isOn: $prefs.smartNames)
                    .disabled(!SmartNamer.isAvailable)
                Text(SmartNamer.isAvailable
                     ? "Names come from the text on screen first, then Apple Intelligence makes them more precise. Everything stays on this Mac."
                     : "Apple Intelligence is off or not supported on this Mac. Names still come from the text on screen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

enum NamingExample {
    static func fileName(style: NamingStyle, template: String) -> String {
        let input = NamingInput(lines: [], app: "Safari", windowTitle: nil, date: Date())
        return Namer.fileName(base: "stripe-pricing-page", input: input, style: style, template: template) + ".png"
    }
}

private struct StorageSettings: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.prefs
        Form {
            Section("Captures") {
                LabeledContent("Save new screenshots to") {
                    HStack {
                        Text(Paths.displayName(of: prefs.saveFolder)).foregroundStyle(.secondary)
                        Button("Choose…") { chooseFolder() }
                    }
                }
                Toggle("Also name screenshots taken with ⇧⌘4 and other apps", isOn: $prefs.watchSystemScreenshots)
                    .onChange(of: prefs.watchSystemScreenshots) { app.restartWatcher() }
            }
            Section("Tidy Desktop") {
                Toggle("Move screenshots off the Desktop", isOn: $prefs.tidyEnabled)
                Picker("After", selection: $prefs.tidyAfterHours) {
                    Text("1 hour").tag(1)
                    Text("1 day").tag(24)
                    Text("3 days").tag(72)
                    Text("1 week").tag(168)
                }
                .disabled(!prefs.tidyEnabled)
                LabeledContent("Library folder") {
                    Button("Show in Finder") { NSWorkspace.shared.open(Paths.library) }
                }
                Text("They move to Pictures › Glimpse, sorted by month, and stay searchable.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onChange(of: prefs.tidyEnabled) { Task { await app.maintain() } }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = app.prefs.saveFolder
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        app.prefs.saveFolder = url
        app.restartWatcher()
    }
}

private struct PrivacySettings: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.prefs
        Form {
            Section {
                Toggle("Safe copy: blur private info in everything you copy", isOn: $prefs.safeCopy)
            } footer: {
                Text("The original file is never changed. Only what goes to the clipboard is blurred.")
            }
            Section("What gets blurred") {
                ForEach(SensitiveKind.allCases, id: \.self) { kind in
                    Label(kind.title, systemImage: "checkmark")
                }
            }
            Section("On your Mac") {
                Label("Text recognition uses Apple Vision on this Mac", systemImage: "cpu")
                Label("Names use Apple Intelligence on this Mac", systemImage: "apple.intelligence")
                Label("No account, no analytics, no uploads", systemImage: "lock")
            }
        }
        .formStyle(.grouped)
    }
}

private struct ShortcutSettings: View {
    var body: some View {
        Form {
            Section("Global shortcuts") {
                shortcut("Capture an area", Shortcut.area.label)
                shortcut("Capture the screen", Shortcut.screen.label)
                shortcut("Capture a window", Shortcut.window.label)
                shortcut("Scrolling capture", Shortcut.scroll.label)
                shortcut("Open the library", Shortcut.library.label)
            }
            Section("While selecting") {
                shortcut("Switch area / window", "Space")
                shortcut("Square selection", "⇧ drag")
                shortcut("Move the selection", "Arrow keys")
                shortcut("Cancel", "Esc")
            }
            Section("In the editor") {
                shortcut("Tools", "V A R H T N P B")
                shortcut("Colors", "1 – 8")
                shortcut("Copy / Save", "⇧⌘C / ⌘S")
            }
        }
        .formStyle(.grouped)
    }

    private func shortcut(_ title: String, _ keys: String) -> some View {
        LabeledContent(title) {
            Text(keys)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        }
    }
}

enum AppVersion {
    static var label: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty || build == "1" ? "Version \(version)" : "Version \(version) (\(build))"
    }
}
