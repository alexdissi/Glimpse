import CoreGraphics
import Foundation

public final class ScrollStitcher {
    private static let columns = 64

    private var segments: [CGImage] = []
    private var previous: [Float] = []
    private var frameWidth = 0
    private var frameHeight = 0
    public private(set) var totalHeight = 0
    public let maximumHeight: Int

    public init(maximumHeight: Int = 40_000) {
        self.maximumHeight = maximumHeight
    }

    public var isFull: Bool { totalHeight >= maximumHeight }
    public var frameCount: Int { segments.count }

    @discardableResult
    public func add(_ frame: CGImage) -> Bool {
        guard let signature = Self.signature(of: frame) else { return false }
        if segments.isEmpty {
            frameWidth = frame.width
            frameHeight = frame.height
            segments.append(frame)
            previous = signature
            totalHeight = frame.height
            return true
        }
        guard frame.width == frameWidth, frame.height == frameHeight, !isFull else { return false }
        guard let offset = Self.offset(previous: previous, current: signature, rows: frameHeight), offset > 0 else {
            return false
        }
        let rows = min(offset, maximumHeight - totalHeight)
        guard rows > 0,
              let fresh = frame.cropping(to: CGRect(x: 0, y: frameHeight - rows, width: frameWidth, height: rows))
        else { return false }
        segments.append(fresh)
        totalHeight += rows
        previous = signature
        return true
    }

    public func render() -> CGImage? {
        guard let first = segments.first else { return nil }
        guard segments.count > 1 else { return first }
        guard let context = CGContext(
            data: nil, width: frameWidth, height: totalHeight, bitsPerComponent: 8, bytesPerRow: 0,
            space: first.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        var top = 0
        for segment in segments {
            let y = totalHeight - top - segment.height
            context.draw(segment, in: CGRect(x: 0, y: y, width: segment.width, height: segment.height))
            top += segment.height
        }
        return context.makeImage()
    }

    static func signature(of image: CGImage) -> [Float]? {
        let columns = Self.columns
        let rows = image.height
        var pixels = [UInt8](repeating: 0, count: columns * rows)
        let ok = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: columns, height: rows))
            return true
        }
        return ok ? pixels.map(Float.init) : nil
    }

    static func offset(previous: [Float], current: [Float], rows: Int) -> Int? {
        let columns = Self.columns
        let band = max(8, min(72, rows / 6))
        let anchors = [rows / 3, rows / 2, rows / 4, (rows * 3) / 5]

        for start in anchors where start + band <= rows {
            guard variance(current, from: start, rows: band) > 40 else { continue }
            var bestOffset = 0
            var bestError = Float.infinity
            for candidate in start...(rows - band) {
                var error: Float = 0
                for row in 0..<band {
                    let a = (candidate + row) * columns
                    let b = (start + row) * columns
                    for column in 0..<columns {
                        error += abs(previous[a + column] - current[b + column])
                    }
                    if error >= bestError { break }
                }
                if error < bestError {
                    bestError = error
                    bestOffset = candidate - start
                }
            }
            let meanError = bestError / Float(band * columns)
            if meanError < 7 { return bestOffset }
        }
        return nil
    }

    private static func variance(_ signature: [Float], from start: Int, rows: Int) -> Float {
        let slice = signature[(start * columns)..<((start + rows) * columns)]
        let mean = slice.reduce(0, +) / Float(slice.count)
        return slice.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Float(slice.count)
    }
}
