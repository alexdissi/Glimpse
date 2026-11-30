import AppKit
import GlimpseCore
import SwiftUI

enum AspectPreset: String, CaseIterable, Identifiable {
    case auto, x, linkedin, square, portrait

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "Auto"
        case .x: "X · 16:9"
        case .linkedin: "LinkedIn · 1.91:1"
        case .square: "Square"
        case .portrait: "Portrait · 4:5"
        }
    }

    var ratio: CGFloat? {
        switch self {
        case .auto: nil
        case .x: 16.0 / 9.0
        case .linkedin: 1.91
        case .square: 1
        case .portrait: 0.8
        }
    }
}

enum FrameStyle: String, CaseIterable, Identifiable {
    case none, light, dark

    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: "None"
        case .light: "Light window"
        case .dark: "Dark window"
        }
    }
}

enum LogoPosition: String, CaseIterable, Identifiable {
    case topLeading, top, topTrailing, leading, center, trailing, bottomLeading, bottom, bottomTrailing

    var id: String { rawValue }

    var anchor: CGPoint {
        switch self {
        case .topLeading: CGPoint(x: 0, y: 1)
        case .top: CGPoint(x: 0.5, y: 1)
        case .topTrailing: CGPoint(x: 1, y: 1)
        case .leading: CGPoint(x: 0, y: 0.5)
        case .center: CGPoint(x: 0.5, y: 0.5)
        case .trailing: CGPoint(x: 1, y: 0.5)
        case .bottomLeading: CGPoint(x: 0, y: 0)
        case .bottom: CGPoint(x: 0.5, y: 0)
        case .bottomTrailing: CGPoint(x: 1, y: 0)
        }
    }
}

struct LogoStyle: Equatable {
    static let placeholder = LogoStyle(
        image: CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!.makeImage()!
    )

    var image: CGImage
    var position: LogoPosition = .bottomTrailing
    var size: Double = 0.08
    var opacity: Double = 1
}

struct BeautifyStyle: Equatable {
    var logo: LogoStyle?
    var background = BackgroundPreset.meshes[0]
    var padding: Double = 0.08
    var corner: Double = 0.016
    var shadow: Double = 0.6
    var grain: Double = 0.2
    var frame: FrameStyle = .none
    var aspect: AspectPreset = .auto
}

enum BeautifyRenderer {
    static func drawLogo(_ logo: LogoStyle, in context: CGContext, canvas: CGSize) {
        let shortest = min(canvas.width, canvas.height)
        let aspect = CGFloat(logo.image.width) / CGFloat(max(logo.image.height, 1))
        var height = shortest * logo.size
        var width = height * aspect
        if width > canvas.width * 0.5 {
            width = canvas.width * 0.5
            height = width / aspect
        }
        let margin = shortest * 0.035
        let anchor = logo.position.anchor
        let x = margin + (canvas.width - width - margin * 2) * anchor.x
        let y = margin + (canvas.height - height - margin * 2) * anchor.y
        context.saveGState()
        context.setAlpha(logo.opacity)
        context.interpolationQuality = .high
        context.draw(logo.image, in: CGRect(x: x, y: y, width: width, height: height))
        context.restoreGState()
    }

    static func hasTransparentEdges(_ image: CGImage) -> Bool {
        guard image.alphaInfo != .none, image.alphaInfo != .noneSkipFirst, image.alphaInfo != .noneSkipLast else { return false }
        let side = 32
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        let corners = [(0, 0), (side - 1, 0), (0, side - 1), (side - 1, side - 1)]
        return corners.contains { x, y in pixels[(y * side + x) * 4 + 3] < 128 }
    }

    static func trimmedToOpaque(_ image: CGImage) -> (image: CGImage, radius: CGFloat) {
        let width = image.width, height = image.height
        guard width > 2, height > 2, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { return (image, 0) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        func opaque(_ x: Int, _ y: Int) -> Bool { pixels[(y * width + x) * 4 + 3] > 230 }
        var top = 0, bottom = height - 1, left = 0, right = width - 1
        let midX = width / 2, midY = height / 2
        while top < midY, !opaque(midX, top) { top += 1 }
        while bottom > midY, !opaque(midX, bottom) { bottom -= 1 }
        while left < midX, !opaque(left, midY) { left += 1 }
        while right > midX, !opaque(right, midY) { right -= 1 }
        let rect = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        guard rect.width > CGFloat(width) * 0.3, rect.height > CGFloat(height) * 0.3 else { return (image, 0) }
        var inset = 0
        while inset < min(right - left, bottom - top) / 4, !opaque(left + inset, top + inset) { inset += 1 }
        let radius = CGFloat(inset) * 3.41
        return (image.cropping(to: rect) ?? image, radius)
    }

    static func render(_ source: CGImage, style: BeautifyStyle) -> CGImage? {
        let transparent = style.frame == .none && hasTransparentEdges(source)
        let trimmed = transparent ? trimmedToOpaque(source) : (image: source, radius: 0)
        let image = trimmed.image
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let longest = max(width, height)
        let chrome: CGFloat = style.frame == .none ? 0 : max(16, longest * 0.03)
        let content = CGSize(width: width, height: height + chrome)
        let padding = style.padding * longest
        var canvas = CGSize(width: content.width + padding * 2, height: content.height + padding * 2)
        if let ratio = style.aspect.ratio {
            if canvas.width / canvas.height < ratio {
                canvas.width = canvas.height * ratio
            } else {
                canvas.height = canvas.width / ratio
            }
        }
        guard let context = CGContext(
            data: nil, width: Int(canvas.width.rounded()), height: Int(canvas.height.rounded()), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        let canvasRect = CGRect(origin: .zero, size: canvas)
        BackgroundPainter.paint(style.background.kind, in: context, rect: canvasRect)
        if style.background.kind != .none {
            BackgroundPainter.grain(style.grain, in: context, rect: canvasRect, scale: max(canvas.width, canvas.height) / 1600)
        }

        let contentRect = CGRect(
            x: (canvas.width - content.width) / 2, y: (canvas.height - content.height) / 2,
            width: content.width, height: content.height
        )
        let radius = max(style.corner * longest, style.frame == .none ? 0 : chrome * 0.45)
        let path = CGPath(roundedRect: contentRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        let imageRect = CGRect(x: contentRect.minX, y: contentRect.minY, width: width, height: height)
        if transparent {
            let windowRadius = max(trimmed.radius, style.corner * longest)
            context.saveGState()
            if style.shadow > 0 {
                context.setShadow(
                    offset: CGSize(width: 0, height: -longest * 0.012 * style.shadow),
                    blur: longest * 0.045 * style.shadow,
                    color: NSColor.black.withAlphaComponent(0.5 * style.shadow).cgColor
                )
            }
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.addPath(CGPath(roundedRect: imageRect, cornerWidth: windowRadius, cornerHeight: windowRadius, transform: nil))
            context.clip()
            context.draw(image, in: imageRect)
            context.endTransparencyLayer()
            context.restoreGState()
            if let logo = style.logo { drawLogo(logo, in: context, canvas: canvas) }
            return context.makeImage()
        }
        if style.shadow > 0 {
            context.saveGState()
            context.setShadow(
                offset: CGSize(width: 0, height: -longest * 0.012 * style.shadow),
                blur: longest * 0.045 * style.shadow,
                color: NSColor.black.withAlphaComponent(0.5 * style.shadow).cgColor
            )
            context.addPath(path)
            context.setFillColor(NSColor.white.cgColor)
            context.fillPath()
            context.restoreGState()
        }
        context.saveGState()
        context.addPath(path)
        context.clip()
        if style.frame != .none {
            let chromeColor = style.frame == .light ? hex(0xF3F3F5) : hex(0x2A2A2D)
            context.setFillColor(chromeColor.cgColor)
            context.fill(contentRect)
            let dot = chrome * 0.36
            let colors = [hex(0xFF5F57), hex(0xFEBC2E), hex(0x28C840)]
            for (index, color) in colors.enumerated() {
                let x = contentRect.minX + chrome * 0.55 + CGFloat(index) * dot * 1.75
                let y = contentRect.maxY - chrome / 2 - dot / 2
                context.setFillColor(color.cgColor)
                context.fillEllipse(in: CGRect(x: x, y: y, width: dot, height: dot))
            }
        }
        context.draw(image, in: imageRect)
        context.restoreGState()
        if style.frame != .none {
            context.addPath(path)
            context.setStrokeColor(NSColor.black.withAlphaComponent(style.frame == .light ? 0.12 : 0.5).cgColor)
            context.setLineWidth(max(1, longest / 1600))
            context.strokePath()
        }
        if let logo = style.logo {
            drawLogo(logo, in: context, canvas: canvas)
        }
        return context.makeImage()
    }
}

@MainActor
@Observable
final class BeautifyModel {
    let shot: Shot
    let image: CGImage
    private let previewSource: CGImage
    var style = BeautifyStyle() { didSet { if style != oldValue { updatePreview() } } }
    var shuffles: [BackgroundPreset] = []
    @ObservationIgnored private(set) var preview: CGImage?
    @ObservationIgnored var onPreview: ((CGImage) -> Void)?
    var status: String?
    @ObservationIgnored private var rendering = false
    @ObservationIgnored private var pendingRender = false

    init(shot: Shot, image: CGImage) {
        self.shot = shot
        self.image = image
        previewSource = ImageFile.scaled(image, maxDimension: 1500)
        style.logo = Self.savedLogo()
        updatePreview()
    }

    private static let logoURL = Paths.applicationSupport.appendingPathComponent("logo.png")

    private static func savedLogo() -> LogoStyle? {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "beautify.logo.enabled"), let image = ImageFile.load(logoURL) else { return nil }
        var logo = LogoStyle(image: image)
        logo.position = LogoPosition(rawValue: defaults.string(forKey: "beautify.logo.position") ?? "") ?? .bottomTrailing
        if defaults.object(forKey: "beautify.logo.size") != nil { logo.size = defaults.double(forKey: "beautify.logo.size") }
        if defaults.object(forKey: "beautify.logo.opacity") != nil { logo.opacity = defaults.double(forKey: "beautify.logo.opacity") }
        return logo
    }

    func importLogo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .svg, .pdf, .image]
        panel.allowsMultipleSelection = false
        panel.prompt = "Use Logo"
        panel.message = "Choose your logo. A PNG with a transparent background looks best."
        guard panel.runModal() == .OK, let url = panel.url, let image = Self.loadLogo(url) else { return }
        try? FileManager.default.createDirectory(at: Paths.applicationSupport, withIntermediateDirectories: true)
        try? ImageFile.writePNG(image, to: Self.logoURL)
        var logo = style.logo ?? LogoStyle(image: image)
        logo.image = image
        style.logo = logo
        saveLogoSettings()
    }

    func removeLogo() {
        style.logo = nil
        UserDefaults.standard.set(false, forKey: "beautify.logo.enabled")
    }

    func saveLogoSettings() {
        guard let logo = style.logo else { return }
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: "beautify.logo.enabled")
        defaults.set(logo.position.rawValue, forKey: "beautify.logo.position")
        defaults.set(logo.size, forKey: "beautify.logo.size")
        defaults.set(logo.opacity, forKey: "beautify.logo.opacity")
    }

    private static func loadLogo(_ url: URL) -> CGImage? {
        if let image = ImageFile.load(url), url.pathExtension.lowercased() != "svg", url.pathExtension.lowercased() != "pdf" {
            return image
        }
        guard let vector = NSImage(contentsOf: url) else { return nil }
        let target: CGFloat = 1024
        let ratio = vector.size.width / max(vector.size.height, 1)
        let size = ratio >= 1 ? NSSize(width: target, height: target / ratio) : NSSize(width: target * ratio, height: target)
        var rect = NSRect(origin: .zero, size: size)
        return vector.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: NSAffineTransform(transform: AffineTransform(scaleByX: size.width / max(vector.size.width, 1), byY: size.height / max(vector.size.height, 1)))])
    }

    private func updatePreview() {
        guard !rendering else {
            pendingRender = true
            return
        }
        rendering = true
        let source = previewSource
        let style = self.style
        Task {
            let rendered = await Task.detached(priority: .userInitiated) { BeautifyRenderer.render(source, style: style) }.value
            if let rendered {
                preview = rendered
                onPreview?(rendered)
            }
            rendering = false
            if pendingRender {
                pendingRender = false
                updatePreview()
            }
        }
    }

    func renderFull() async -> CGImage? {
        let image = self.image, style = self.style
        return await Task.detached(priority: .userInitiated) { BeautifyRenderer.render(image, style: style) }.value
    }

    func flash(_ message: String) {
        status = message
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            if status == message { status = nil }
        }
    }
}

struct BeautifyView: View {
    @Bindable var model: BeautifyModel
    @Environment(AppModel.self) private var app
    @State private var category: BackgroundCategory = .mesh
    @State private var showCustom = false
    @State private var customFrom = Color(red: 1, green: 0.37, blue: 0.43)
    @State private var customTo = Color(red: 0.26, green: 0.81, blue: 0.64)
    @State private var customAngle: Double = 135

    private var presets: [BackgroundPreset] {
        let base = BackgroundPreset.all.filter { $0.category == category }
        return category == .mesh ? model.shuffles + base : base
    }

    private func logoBinding<Value>(_ keyPath: WritableKeyPath<LogoStyle, Value>) -> Binding<Value> {
        Binding(
            get: { (model.style.logo ?? LogoStyle.placeholder)[keyPath: keyPath] },
            set: { value in
                model.style.logo?[keyPath: keyPath] = value
                model.saveLogoSettings()
            }
        )
    }

    private func applyCustom() {
        model.style.background = BackgroundPreset(
            id: "Custom", category: .gradients,
            kind: .linear([NSColor(customFrom), NSColor(customTo)], angle: customAngle)
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            EditorBackdrop()
                .overlay { BeautifyPreview(model: model) }
            .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .layoutPriority(-1)
            .overlay(alignment: .bottom) {
                if let status = model.status {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .glassEffect(.regular, in: Capsule())
                        .padding(.bottom, 22)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: model.status)

            Form {
                Section("Background") {
                    Picker("Kind", selection: $category) {
                        ForEach(BackgroundCategory.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 30, maximum: 52), spacing: 8), count: 5), spacing: 8) {
                        ForEach(presets) { preset in
                            Button {
                                model.style.background = preset
                            } label: {
                                swatch(preset)
                            }
                            .buttonStyle(.plain)
                            .help(preset.id)
                        }
                    }
                    .padding(.vertical, 4)
                    HStack {
                        Button {
                            let preset = BackgroundPreset.shuffled()
                            model.shuffles.insert(preset, at: 0)
                            if model.shuffles.count > 9 { model.shuffles.removeLast() }
                            category = .mesh
                            model.style.background = preset
                        } label: {
                            Label("Shuffle", systemImage: "dice")
                        }
                        Spacer()
                        Button {
                            showCustom.toggle()
                        } label: {
                            Label("Custom", systemImage: "eyedropper")
                        }
                    }
                    if showCustom {
                        HStack(spacing: 14) {
                            ColorPicker("From", selection: $customFrom, supportsOpacity: false)
                            ColorPicker("To", selection: $customTo, supportsOpacity: false)
                            Spacer(minLength: 0)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        LabeledContent("Angle") { Slider(value: $customAngle, in: 0...360) }
                    }
                }
                Section("Logo") {
                    if let logo = model.style.logo {
                        HStack(spacing: 12) {
                            Image(decorative: logo.image, scale: 1)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 44, height: 44)
                                .padding(4)
                                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 6) {
                                Button("Replace…") { model.importLogo() }
                                Button("Remove", role: .destructive) { model.removeLogo() }
                            }
                            .buttonStyle(.link)
                            Spacer()
                            LogoPositionPicker(selection: logoBinding(\.position))
                        }
                        LabeledContent("Size") { Slider(value: logoBinding(\.size), in: 0.03...0.3) }
                        LabeledContent("Opacity") { Slider(value: logoBinding(\.opacity), in: 0.15...1) }
                    } else {
                        Button {
                            model.importLogo()
                        } label: {
                            Label("Add Your Logo…", systemImage: "plus.square.dashed")
                        }
                        Text("It stays in place for your next images.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Effects") {
                    LabeledContent("Grain") { Slider(value: $model.style.grain, in: 0...1) }
                    Picker("Frame", selection: $model.style.frame) {
                        ForEach(FrameStyle.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section("Layout") {
                    Picker("Size", selection: $model.style.aspect) {
                        ForEach(AspectPreset.allCases) { Text($0.title).tag($0) }
                    }
                    LabeledContent("Padding") { Slider(value: $model.style.padding, in: 0...0.25) }
                    LabeledContent("Corners") { Slider(value: $model.style.corner, in: 0...0.05) }
                    LabeledContent("Shadow") { Slider(value: $model.style.shadow, in: 0...1) }
                }
            }
            .onChange(of: customFrom) { applyCustom() }
            .onChange(of: customTo) { applyCustom() }
            .onChange(of: customAngle) { applyCustom() }
            .formStyle(.grouped)
            .frame(width: 360)
            .frame(maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task {
                        guard let image = await model.renderFull() else { return }
                        Clipboard.copy(image: image)
                        model.flash("Copied")
                    }
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                Button {
                    Task {
                        guard let image = await model.renderFull() else { return }
                        if await app.saveCopy(of: model.shot, image: image, suffix: "beautified") != nil {
                            model.flash("Saved to library")
                        }
                    }
                } label: {
                    Label("Save Copy", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s", modifiers: .command)
                .buttonStyle(.glassProminent)
            }
        }
    }

    private func swatch(_ preset: BackgroundPreset) -> some View {
        let selected = model.style.background.id == preset.id
        return ZStack {
            if case .none = preset.kind {
                RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.quaternary)
                Image(systemName: "nosign").foregroundStyle(.secondary)
            } else if let image = BackgroundPainter.swatch(preset) {
                Image(nsImage: image)
                    .resizable()
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.primary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(selected ? Color.primary : .clear, lineWidth: 2).padding(-3))
    }
}

struct BeautifyPreview: NSViewRepresentable {
    let model: BeautifyModel

    func makeNSView(context: Context) -> BeautifyPreviewView {
        let view = BeautifyPreviewView()
        view.image = model.preview
        model.onPreview = { [weak view] image in view?.image = image }
        return view
    }

    func updateNSView(_ view: BeautifyPreviewView, context: Context) {}
}

final class BeautifyPreviewView: NSView {
    private let imageLayer = CALayer()
    private let inset: CGFloat = 40

    var image: CGImage? {
        didSet {
            guard image !== oldValue else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            imageLayer.contents = image
            layoutImage()
            CATransaction.commit()
        }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        imageLayer.contentsGravity = .resize
        imageLayer.magnificationFilter = .linear
        imageLayer.minificationFilter = .trilinear
        imageLayer.shadowColor = NSColor.black.cgColor
        imageLayer.shadowOpacity = 0.12
        imageLayer.shadowRadius = 12
        imageLayer.shadowOffset = CGSize(width: 0, height: -4)
        layer?.addSublayer(imageLayer)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layoutImage()
        CATransaction.commit()
    }

    private func layoutImage() {
        let available = bounds.insetBy(dx: inset, dy: inset)
        guard let image, available.width > 0, available.height > 0, image.width > 0, image.height > 0 else {
            imageLayer.frame = .zero
            return
        }
        let scale = min(available.width / CGFloat(image.width), available.height / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        imageLayer.frame = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
        imageLayer.shadowPath = CGPath(rect: imageLayer.bounds, transform: nil)
    }
}

struct LogoPositionPicker: View {
    @Binding var selection: LogoPosition

    var body: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        let position = LogoPosition.allCases[row * 3 + column]
                        Button {
                            selection = position
                        } label: {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(selection == position ? Color.primary : Color.primary.opacity(0.12))
                                .frame(width: 16, height: 12)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(position.rawValue)
                    }
                }
            }
        }
        .padding(5)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
