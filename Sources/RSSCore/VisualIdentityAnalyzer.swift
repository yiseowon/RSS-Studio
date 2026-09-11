import AVFoundation
import Foundation
import ImageIO
import Vision

public struct VisualIdentityReport: Codable, Hashable, Sendable {
    public var sampledFrames: Int
    public var referenceCount: Int?
    public var faceDetectedFrames: Int?
    public var usedFaceFocus: Bool?
    public var averageReferenceDistance: Double
    public var maximumTemporalDistance: Double

    public init(sampledFrames: Int, averageReferenceDistance: Double, maximumTemporalDistance: Double, referenceCount: Int? = nil, faceDetectedFrames: Int? = nil, usedFaceFocus: Bool? = nil) {
        self.sampledFrames = sampledFrames
        self.referenceCount = referenceCount
        self.faceDetectedFrames = faceDetectedFrames
        self.usedFaceFocus = usedFaceFocus
        self.averageReferenceDistance = averageReferenceDistance
        self.maximumTemporalDistance = maximumTemporalDistance
    }

    public var faceDetectionRate: Double? {
        guard usedFaceFocus == true, sampledFrames > 0, let faceDetectedFrames else { return nil }
        return Double(faceDetectedFrames) / Double(sampledFrames)
    }

    public var suggestsReview: Bool {
        maximumTemporalDistance > 12 || (faceDetectionRate.map { sampledFrames >= 3 && $0 < 0.6 } ?? false)
    }

    public var reviewReason: String? {
        if let rate = faceDetectionRate, sampledFrames >= 3, rate < 0.6 {
            return "얼굴 감지가 불안정합니다 · \(faceDetectedFrames ?? 0)/\(sampledFrames) 프레임"
        }
        if maximumTemporalDistance > 12 { return "프레임 사이에서 캐릭터 외형이 크게 달라집니다." }
        return nil
    }
}

public enum VisualIdentityAnalyzerError: LocalizedError {
    case unreadableReference, missingVideoTrack, unavailableFeaturePrint

    public var errorDescription: String? {
        switch self {
        case .unreadableReference: "The identity source image could not be read."
        case .missingVideoTrack: "The Take has no video track for identity review."
        case .unavailableFeaturePrint: "Apple Vision could not describe one of the sampled frames."
        }
    }
}

public struct VisualIdentityAnalyzer: Sendable {
    public init() {}

    public func analyze(referenceData: Data, videoURL: URL, maximumSamples: Int = 5) async throws -> VisualIdentityReport {
        try await analyze(referenceData: [referenceData], videoURL: videoURL, maximumSamples: maximumSamples)
    }

    public func analyze(referenceData: [Data], videoURL: URL, maximumSamples: Int = 5) async throws -> VisualIdentityReport {
        let references = referenceData.compactMap { data -> CGImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        guard !references.isEmpty else { throw VisualIdentityAnalyzerError.unreadableReference }
        let asset = AVURLAsset(url: videoURL)
        guard !(try await asset.loadTracks(withMediaType: .video)).isEmpty else { throw VisualIdentityAnalyzerError.missingVideoTrack }
        let duration = try await asset.load(.duration).seconds
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let count = max(2, maximumSamples)
        var frames: [CGImage] = []
        for index in 0..<count {
            let seconds = duration * Double(index) / Double(count)
            frames.append(try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image)
        }
        return try Self.compare(references: references, frames: frames)
    }

    public static func compare(reference: CGImage, frames: [CGImage]) throws -> VisualIdentityReport {
        try compare(references: [reference], frames: frames)
    }

    public static func compare(references: [CGImage], frames: [CGImage]) throws -> VisualIdentityReport {
        guard !references.isEmpty else { throw VisualIdentityAnalyzerError.unreadableReference }
        guard !frames.isEmpty else { throw VisualIdentityAnalyzerError.unavailableFeaturePrint }
        let referenceFaces = references.compactMap(largestFaceCrop)
        let usesFaceFocus = !referenceFaces.isEmpty
        let frameFaces = usesFaceFocus ? frames.compactMap(largestFaceCrop) : []
        let comparisonReferences = referenceFaces.isEmpty ? references : referenceFaces
        let comparisonFrames = frameFaces.isEmpty ? frames : frameFaces
        let referenceFeatures = try comparisonReferences.map(feature)
        let features = try comparisonFrames.map(feature)
        let referenceDistances = try features.map { frame in
            try referenceFeatures.map { try distance($0, frame) }.min() ?? 0
        }
        let temporalDistances = try zip(features, features.dropFirst()).map(distance)
        return VisualIdentityReport(
            sampledFrames: frames.count,
            averageReferenceDistance: referenceDistances.reduce(0, +) / Double(referenceDistances.count),
            maximumTemporalDistance: temporalDistances.max() ?? 0,
            referenceCount: references.count,
            faceDetectedFrames: usesFaceFocus ? frameFaces.count : nil,
            usedFaceFocus: usesFaceFocus
        )
    }

    private static func largestFaceCrop(in image: CGImage) -> CGImage? {
        let request = VNDetectFaceRectanglesRequest()
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil,
              let face = request.results?.max(by: { area($0.boundingBox) < area($1.boundingBox) }) else { return nil }
        let padding = max(face.boundingBox.width, face.boundingBox.height) * 0.28
        let normalized = face.boundingBox.insetBy(dx: -padding, dy: -padding)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        let crop = CGRect(
            x: normalized.minX * CGFloat(image.width),
            y: (1 - normalized.maxY) * CGFloat(image.height),
            width: normalized.width * CGFloat(image.width),
            height: normalized.height * CGFloat(image.height)
        ).integral
        guard crop.width > 1, crop.height > 1 else { return nil }
        return image.cropping(to: crop)
    }

    private static func area(_ rect: CGRect) -> CGFloat { rect.width * rect.height }

    private static func feature(_ image: CGImage) throws -> VNFeaturePrintObservation {
        let request = VNGenerateImageFeaturePrintRequest()
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let result = request.results?.first as? VNFeaturePrintObservation else { throw VisualIdentityAnalyzerError.unavailableFeaturePrint }
        return result
    }

    private static func distance(_ first: VNFeaturePrintObservation, _ second: VNFeaturePrintObservation) throws -> Double {
        var value: Float = 0
        try first.computeDistance(&value, to: second)
        return Double(value)
    }
}
