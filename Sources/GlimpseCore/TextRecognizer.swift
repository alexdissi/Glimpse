import CoreGraphics
import Foundation
import Vision

public struct RecognizedText: Sendable {
    public var boxes: ShotBoxes

    public init(boxes: ShotBoxes) {
        self.boxes = boxes
    }

    public var lines: [TextBox] { boxes.lines }
    public var fullText: String { boxes.lines.map(\.text).joined(separator: "\n") }
}

public enum TextRecognizer {
    public static func recognize(_ image: CGImage) throws -> RecognizedText {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        if image.height > image.width * 4 {
            request.minimumTextHeight = 0
        }

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])

        let observations = (request.results ?? []).sorted { a, b in
            let ay = 1 - a.boundingBox.maxY, by = 1 - b.boundingBox.maxY
            if abs(ay - by) > 0.004 { return ay < by }
            return a.boundingBox.minX < b.boundingBox.minX
        }

        var boxes = ShotBoxes()
        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let string = candidate.string
            boxes.lines.append(TextBox(text: string, rect: flipped(observation.boundingBox)))

            string.enumerateSubstrings(in: string.startIndex..<string.endIndex, options: .byWords) { word, range, _, _ in
                guard let word, let box = try? candidate.boundingBox(for: range) else { return }
                boxes.words.append(TextBox(text: word, rect: flipped(box.boundingBox)))
            }

            for match in SensitiveDetector.matches(in: string) {
                guard let box = try? candidate.boundingBox(for: match.range) else { continue }
                boxes.sensitive.append(TextBox(text: match.kind.rawValue, rect: flipped(box.boundingBox)))
            }
        }
        return RecognizedText(boxes: boxes)
    }

    static func flipped(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }
}
