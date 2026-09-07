import AVFoundation
import Foundation
import ImageIO
import Vision

public struct VisualIdentityReport: Codable, Hashable, Sendable {
    public var sampledFrames: Int
    public var averageReferenceDistance: Double
    public var maximumTemporalDistance: Double

    public init(sampledFrames: Int, averageReferenceDistance: Double, maximumTemporalDistance: Double) {
        self.sampledFrames = sampledFrames
        self.averageReferenceDistance = averageReferenceDistance
        self.maximumTemporalDistance = maximumTemporalDistance
    }

    public var suggestsReview: Bool { maximumTemporalDistance > 12 }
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
        guard let source = CGImageSourceCreateWithData(referenceData as CFData, nil),
              let reference = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw VisualIdentityAnalyzerError.unreadableReference }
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
        return try Self.compare(reference: reference, frames: frames)
    }

    public static func compare(reference: CGImage, frames: [CGImage]) throws -> VisualIdentityReport {
        guard !frames.isEmpty else { throw VisualIdentityAnalyzerError.unavailableFeaturePrint }
        let referenceFeature = try feature(reference)
        let features = try frames.map(feature)
        let referenceDistances = try features.map { try distance(referenceFeature, $0) }
        let first = features[0]
        let temporalDistances = try features.dropFirst().map { try distance(first, $0) }
        return VisualIdentityReport(
            sampledFrames: frames.count,
            averageReferenceDistance: referenceDistances.reduce(0, +) / Double(referenceDistances.count),
            maximumTemporalDistance: temporalDistances.max() ?? 0
        )
    }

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
