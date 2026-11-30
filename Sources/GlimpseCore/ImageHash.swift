import CoreGraphics
import Foundation

public enum ImageHash {
    public static func dHash(_ image: CGImage) -> UInt64 {
        let width = 9, height = 8
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return 0 }
        var hash: UInt64 = 0
        for row in 0..<height {
            for column in 0..<(width - 1) {
                hash <<= 1
                if pixels[row * width + column] > pixels[row * width + column + 1] { hash |= 1 }
            }
        }
        return hash
    }

    public static func distance(_ a: UInt64, _ b: UInt64) -> Int {
        (a ^ b).nonzeroBitCount
    }

    public static func duplicateGroups(_ shots: [Shot], threshold: Int = 3) -> [[Shot]] {
        var parent = Array(shots.indices)
        func root(_ index: Int) -> Int {
            var current = index
            while parent[current] != current {
                parent[current] = parent[parent[current]]
                current = parent[current]
            }
            return current
        }
        for i in shots.indices where shots[i].hash != 0 {
            for j in (i + 1)..<shots.count where shots[j].hash != 0 {
                guard abs(shots[i].width - shots[j].width) <= 4, abs(shots[i].height - shots[j].height) <= 4 else { continue }
                if distance(shots[i].hash, shots[j].hash) <= threshold {
                    parent[root(j)] = root(i)
                }
            }
        }
        var groups: [Int: [Shot]] = [:]
        for index in shots.indices { groups[root(index), default: []].append(shots[index]) }
        return groups.values
            .filter { $0.count > 1 }
            .map { $0.sorted { $0.created > $1.created } }
            .sorted { ($0.first?.created ?? .distantPast) > ($1.first?.created ?? .distantPast) }
    }
}
