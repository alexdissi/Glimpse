import CoreImage
import GlimpseCore

enum Redactor {
    private static let context = CIContext(options: [.cacheIntermediates: false, .useSoftwareRenderer: false])

    static func pixelRect(_ normalized: CGRect, width: Int, height: Int) -> CGRect {
        CGRect(
            x: normalized.minX * CGFloat(width),
            y: normalized.minY * CGFloat(height),
            width: normalized.width * CGFloat(width),
            height: normalized.height * CGFloat(height)
        )
    }

    static func redact(_ image: CGImage, boxes: [TextBox]) -> CGImage {
        guard !boxes.isEmpty else { return image }
        let rects = boxes.map { pixelRect($0.rect, width: image.width, height: image.height) }
        return pixelate(image, topLeftRects: rects)
    }

    static func pixelate(_ image: CGImage, topLeftRects: [CGRect]) -> CGImage {
        let input = CIImage(cgImage: image)
        let height = CGFloat(image.height)
        var output = input
        for rect in topLeftRects {
            let flipped = CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
                .insetBy(dx: -4, dy: -3)
                .intersection(input.extent)
                .integral
            guard !flipped.isEmpty else { continue }
            let scale = max(8, min(flipped.height / 1.6, 40))
            let mosaic = input.clampedToExtent()
                .applyingFilter("CIPixellate", parameters: [
                    kCIInputScaleKey: scale,
                    kCIInputCenterKey: CIVector(x: flipped.minX, y: flipped.minY),
                ])
                .cropped(to: flipped)
            output = mosaic.composited(over: output)
        }
        return context.createCGImage(output, from: input.extent) ?? image
    }
}
