import AppKit
import GlimpseCore
import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @AppStorage("onboardingStep") private var step = 0

    private let count = 6

    var body: some View {
        ZStack {
            OnboardingBackdrop()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if step > 0 {
                        Button {
                            step -= 1
                        } label: {
                            Label("Back", systemImage: "chevron.left")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.leftArrow, modifiers: [])
                        .transition(.opacity)
                    }
                }
                .frame(height: 40)
                .padding(.horizontal, 14)

                Spacer(minLength: 0)
                page
                    .id(step)
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 24)
                    .transition(.asymmetric(
                        insertion: .modifier(active: SoftFade(amount: 1, rise: 8), identity: SoftFade(amount: 0, rise: 8)),
                        removal: .modifier(active: SoftFade(amount: 1, rise: -6), identity: SoftFade(amount: 0, rise: -6))
                    ))
                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    ForEach(0..<count, id: \.self) { index in
                        Capsule()
                            .fill(index == step ? Color.primary : Color.primary.opacity(0.14))
                            .frame(width: index == step ? 18 : 6, height: 6)
                    }
                }
                .padding(.top, 18)
                .padding(.bottom, 22)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.42), value: step)
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case 0: WelcomePage(next: next)
        case 1: PermissionPage(next: next)
        case 2: NamingPage(next: next)
        case 3: DefaultsPage(next: next)
        case 4: IconPage(next: next)
        default: TryItPage(finish: finish)
        }
    }

    private func next() {
        step = min(step + 1, count - 1)
    }

    private func finish() {
        step = 0
        app.closeOnboarding()
    }
}

private struct SoftFade: ViewModifier {
    let amount: Double
    let rise: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(1 - amount)
            .blur(radius: amount * 4)
            .offset(y: amount * rise)
    }
}

private struct Page<Picture: View, Content: View, Actions: View>: View {
    let title: String
    let subtitle: String
    var pictureHeight: CGFloat = 150
    @ViewBuilder let picture: Picture
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            picture
                .frame(height: pictureHeight)
                .frame(maxWidth: .infinity)
                .padding(.bottom, pictureHeight > 0 ? 22 : 0)
            Text(title)
                .font(.system(size: 24, weight: .semibold))
                .tracking(-0.4)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 330)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            content
            VStack(spacing: 10) { actions }
                .padding(.top, 24)
        }
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    var hint = "↩"

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.label
            if !hint.isEmpty {
                Text(hint).opacity(0.5).font(.system(size: 11, weight: .medium))
            }
        }
        .font(.system(size: 13.5, weight: .medium))
        .foregroundStyle(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 200)
        .frame(height: 36)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(configuration.isPressed ? 0.78 : 0.94)))
        .scaleEffect(configuration.isPressed ? 0.98 : 1)
        .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        .contentShape(Rectangle())
    }
}

private struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(configuration.isPressed ? .primary : .secondary)
            .contentShape(Rectangle())
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
    }
}

private struct SwitchRow: View {
    var symbol: String?
    let title: String
    var detail: String?
    @Binding var isOn: Bool
    var showsDivider = false

    var body: some View {
        VStack(spacing: 0) {
            if showsDivider { Divider().padding(.leading, symbol == nil ? 14 : 42) }
            HStack(spacing: 12) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13.5))
                    if let detail {
                        Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Toggle("", isOn: $isOn)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .onTapGesture { isOn.toggle() }
        }
    }
}

private struct WelcomePage: View {
    let next: () -> Void
    @State private var ripple = false
    @State private var float = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Page(
            title: "Welcome to Glimpse",
            subtitle: "Every screenshot gets a real name and its text read, so you find it again in a second."
        ) {
            ZStack {
                ForEach(0..<2, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Color.brand.opacity(0.45), lineWidth: 1)
                        .frame(width: 92, height: 92)
                        .scaleEffect(ripple ? 1.6 : 0.95)
                        .opacity(ripple ? 0 : 0.8)
                        .animation(
                            reduceMotion ? nil : .easeOut(duration: 3.6).repeatForever(autoreverses: false).delay(Double(index) * 1.8),
                            value: ripple
                        )
                }
                AppIconImage(size: 112)
                    .offset(y: float ? -4 : 0)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 3).repeatForever(autoreverses: true), value: float)
            }
            .onAppear {
                ripple = true
                float = true
            }
        } content: {
            EmptyView()
        } actions: {
            Button("Get started", action: next)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
    }
}

private struct PermissionPage: View {
    let next: () -> Void
    @Environment(AppModel.self) private var app
    @State private var asked = false

    var body: some View {
        Page(
            title: "Allow screen capture",
            subtitle: "macOS asks before any app can see the screen. Glimpse only looks when you capture."
        ) {
            Card {
                HStack(spacing: 12) {
                    AppIconImage(size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Glimpse").font(.system(size: 13.5, weight: .medium))
                        Text("Screen & System Audio Recording").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Toggle("", isOn: .constant(app.hasPermission))
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                        .allowsHitTesting(false)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
            .frame(width: 330)
            .animation(.smooth, value: app.hasPermission)
        } content: {
            if app.hasPermission {
                Label("Allowed", systemImage: "checkmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.green)
                    .padding(.top, 16)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if asked {
                Text("Switch Glimpse on, then restart it. You'll land right back here.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 14)
                    .transition(.opacity)
            }
        } actions: {
            if app.hasPermission {
                Button("Continue", action: next)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            } else if asked {
                Button("Restart Glimpse") { app.relaunch() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                Button("Open System Settings again", action: openSettings)
                    .buttonStyle(GhostButtonStyle())
            } else {
                Button("Open System Settings", action: openSettings)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                Button("I'll do it later", action: next)
                    .buttonStyle(GhostButtonStyle())
            }
        }
        .animation(.smooth(duration: 0.3), value: asked)
        .animation(.smooth(duration: 0.3), value: app.hasPermission)
        .task {
            while !Task.isCancelled {
                app.hasPermission = ScreenCapturer.hasPermission
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func openSettings() {
        asked = true
        ScreenCapturer.requestPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}

private struct NamingPage: View {
    let next: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.prefs
        Page(
            title: "Names that make sense",
            subtitle: "Pick a style. You can change it later in Settings.",
            pictureHeight: 110
        ) {
            TypingFileName(target: NamingExample.fileName(style: prefs.namingStyle, template: Namer.defaultTemplate))
        } content: {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    ForEach([NamingStyle.clean, .dated, .byApp]) { style in
                        Button {
                            prefs.namingStyle = style
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(style.title).font(.system(size: 13, weight: .medium))
                                Text(NamingExample.fileName(style: style, template: Namer.defaultTemplate))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(prefs.namingStyle == style ? Color.brand : Color.primary.opacity(0.08), lineWidth: prefs.namingStyle == style ? 1.5 : 0.5)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Card {
                    SwitchRow(
                        symbol: "sparkle",
                        title: "Sharper names with Apple Intelligence",
                        detail: SmartNamer.isAvailable ? "Runs on this Mac" : "Turn on Apple Intelligence in System Settings",
                        isOn: $prefs.smartNames
                    )
                    .disabled(!SmartNamer.isAvailable)
                }
            }
            .padding(.top, 20)
            .animation(.smooth(duration: 0.25), value: prefs.namingStyle)
        } actions: {
            Button("Continue", action: next)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
    }
}

private struct TypingFileName: View {
    let target: String
    @State private var shown = TypingFileName.original
    @State private var typing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let original = "Screenshot 2026-11-30 at 11.42.07.png"

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(for: .png))
                .resizable()
                .frame(width: 26, height: 26)
            HStack(spacing: 1) {
                Text(shown)
                    .font(.system(size: 12.5, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Rectangle()
                    .fill(Color.brand)
                    .frame(width: 1.5, height: 15)
                    .opacity(typing ? 1 : 0)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 380)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        .task(id: target) {
            guard !reduceMotion else {
                shown = target
                return
            }
            shown = Self.original
            try? await Task.sleep(for: .milliseconds(420))
            typing = true
            for length in 0...target.count {
                guard !Task.isCancelled else { return }
                shown = String(target.prefix(length))
                try? await Task.sleep(for: .milliseconds(26))
            }
            try? await Task.sleep(for: .milliseconds(600))
            typing = false
        }
    }
}

private struct DefaultsPage: View {
    let next: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.prefs
        Page(
            title: "A few defaults",
            subtitle: "Switch off anything you don't want.",
            pictureHeight: 0
        ) {
            EmptyView()
        } content: {
            Card {
                SwitchRow(symbol: "eye.slash", title: "Blur private info when copying", detail: "Emails, keys and card numbers", isOn: $prefs.safeCopy)
                SwitchRow(symbol: "tray", title: "Tidy the Desktop", detail: "Moves screenshots older than a day", isOn: $prefs.tidyEnabled, showsDivider: true)
                SwitchRow(symbol: "command", title: "Also name ⇧⌘4 screenshots", detail: "Ones taken with the macOS shortcut", isOn: $prefs.watchSystemScreenshots, showsDivider: true)
                SwitchRow(symbol: "power", title: "Open at login", detail: "Stays in the menu bar", isOn: $prefs.launchAtLogin, showsDivider: true)
            }
            .padding(.top, 22)
            .onChange(of: prefs.watchSystemScreenshots) { app.restartWatcher() }
        } actions: {
            Button("Continue", action: next)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
    }
}

private struct IconPage: View {
    let next: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.prefs
        Page(
            title: "Pick an icon",
            subtitle: "Classic is the default. You can switch any time in Settings.",
            pictureHeight: 112
        ) {
            AppIconImage(size: 112, style: prefs.appIcon)
                .id(prefs.appIcon)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: prefs.appIcon)
        } content: {
            AppIconPicker(selection: $prefs.appIcon, size: 58)
                .padding(.top, 22)
        } actions: {
            Button("Continue", action: next)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
    }
}

private struct TryItPage: View {
    let finish: () -> Void
    @Environment(AppModel.self) private var app
    @State private var startID: Int64?
    @State private var captured: Shot?

    var body: some View {
        Group {
            if let captured {
                Page(
                    title: "That was easy",
                    subtitle: "Saved, named and searchable. Press ⇧⌘2 whenever you need it."
                ) {
                    VStack(spacing: 8) {
                        ThumbnailView(url: captured.url, maxPixel: 800)
                            .aspectRatio(CGFloat(max(captured.width, 1)) / CGFloat(max(captured.height, 1)), contentMode: .fit)
                            .frame(maxWidth: 300, maxHeight: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
                        Text(captured.fileName)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                } content: {
                    EmptyView()
                } actions: {
                    Button("Open Library") {
                        finish()
                        app.openLibrary(selecting: captured)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    Button("Done", action: finish)
                        .buttonStyle(GhostButtonStyle())
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                Page(
                    title: "Take your first one",
                    subtitle: "Press ⇧⌘2 and drag over anything. Click a window to grab just that window."
                ) {
                    HStack(spacing: 8) {
                        ForEach(["⇧", "⌘", "2"], id: \.self) { key in
                            Text(key)
                                .font(.system(size: 22, weight: .medium))
                                .frame(width: 58, height: 58)
                                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
                                .shadow(color: .black.opacity(0.1), radius: 0, y: 2)
                        }
                    }
                } content: {
                    EmptyView()
                } actions: {
                    Button("Capture an area") { app.captureArea() }
                        .buttonStyle(PrimaryButtonStyle(hint: "⇧⌘2"))
                    Button("Skip", action: finish)
                        .buttonStyle(GhostButtonStyle())
                }
            }
        }
        .animation(.smooth(duration: 0.4), value: captured)
        .onAppear { startID = app.lastCaptured?.id }
        .onChange(of: app.lastCaptured) { _, shot in
            guard let shot, shot.id != startID || captured != nil else { return }
            captured = shot
        }
    }
}

private struct OnboardingBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let spacing: CGFloat = 22
    private let interval = 1.5
    private let lifetime = 3.4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                drawGlow(in: &context, size: size, time: time)
                drawGrid(in: &context, size: size, time: time)
                if !reduceMotion { drawMarquees(in: &context, size: size, time: time) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawGlow(in context: inout GraphicsContext, size: CGSize, time: Double) {
        let phase = time / 16 * .pi
        let center = CGPoint(x: size.width / 2 + sin(phase) * 70, y: size.height * 0.44 + cos(phase * 1.3) * 26)
        let radius = 280 * (1 + sin(phase * 0.7) * 0.06)
        let strength = scheme == .dark ? 0.2 : 0.12
        var glow = context
        glow.scaleBy(x: 1, y: 0.75)
        let scaled = CGPoint(x: center.x, y: center.y / 0.75)
        glow.fill(
            Path(ellipseIn: CGRect(x: scaled.x - radius, y: scaled.y - radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(
                Gradient(colors: [Color.brand.opacity(strength), Color.brand.opacity(0)]),
                center: scaled, startRadius: 0, endRadius: radius
            )
        )
    }

    private func drawGrid(in context: inout GraphicsContext, size: CGSize, time: Double) {
        let shift = CGFloat((time * 0.55).truncatingRemainder(dividingBy: Double(spacing)))
        let center = CGPoint(x: size.width / 2, y: size.height * 0.46)
        let reach = CGSize(width: size.width * 0.62, height: size.height * 0.58)
        let base = scheme == .dark ? 0.09 : 0.11
        let ink: Color = scheme == .dark ? .white : .black
        for x in stride(from: shift - spacing, through: size.width, by: spacing) {
            for y in stride(from: shift - spacing, through: size.height, by: spacing) {
                let dx = (x - center.x) / reach.width
                let dy = (y - center.y) / reach.height
                let falloff = max(0, 1 - sqrt(dx * dx + dy * dy) / 0.78)
                guard falloff > 0.02 else { continue }
                context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)), with: .color(ink.opacity(base * falloff)))
            }
        }
    }

    private func drawMarquees(in context: inout GraphicsContext, size: CGSize, time: Double) {
        let latest = Int(floor(time / interval))
        let zone = max(60, (size.width - 440) / 2 - 24)
        for slot in (latest - 2)...latest {
            let age = time - Double(slot) * interval
            guard age >= 0, age < lifetime else { continue }
            var random = BackdropRandom(seed: UInt64(bitPattern: Int64(slot)))
            let left = random.next() < 0.5
            let width = min(zone, 60 + random.next() * 120)
            let height = 36 + random.next() * 90
            let x = left ? 16 + random.next() * max(0, zone - width) : size.width - 16 - width - random.next() * max(0, zone - width)
            let y = 56 + random.next() * max(0, size.height - 150 - height)

            let growth = 1 - pow(1 - min(age / (lifetime * 0.42), 1), 3)
            let fadeIn = min(age / (lifetime * 0.08), 1)
            let fadeOut = age > lifetime * 0.78 ? max(0, 1 - (age - lifetime * 0.78) / (lifetime * 0.22)) : 1
            let opacity = 0.9 * fadeIn * fadeOut
            let rect = CGRect(x: x, y: y, width: width * growth, height: height * growth)

            var layer = context
            layer.opacity = opacity
            let path = Path(roundedRect: rect, cornerRadius: 3)
            layer.fill(path, with: .color(Color.brand.opacity(0.05)))
            layer.stroke(path, with: .color(Color.brand.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            for corner in [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)] {
                let handle = Path(ellipseIn: CGRect(x: corner.x - 2.5, y: corner.y - 2.5, width: 5, height: 5))
                layer.fill(handle, with: .color(Color(nsColor: .windowBackgroundColor)))
                layer.stroke(handle, with: .color(Color.brand), lineWidth: 1)
            }
            let labelOpacity = age < lifetime * 0.38 ? 0 : min(1, (age - lifetime * 0.38) / (lifetime * 0.1))
            if labelOpacity > 0 {
                var label = layer
                label.opacity = opacity * labelOpacity * 0.9
                let text = Text("\(Int(width * 2)) × \(Int(height * 2))")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.brand)
                label.draw(text, at: CGPoint(x: rect.maxX, y: rect.maxY + 6), anchor: .topTrailing)
            }
        }
    }
}

private struct BackdropRandom {
    var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x2545_F491_4F6C_DD1D }

    mutating func next() -> CGFloat {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return CGFloat((state >> 33) % 1_000_000) / 1_000_000
    }
}
