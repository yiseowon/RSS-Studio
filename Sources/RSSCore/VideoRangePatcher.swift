import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct FrameRange: Codable, Hashable, Sendable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        precondition(start >= 0 && end >= start)
        self.start = start
        self.end = end
    }

    public var frameCount: Int { end - start + 1 }
}

public enum VideoRangePatchError: LocalizedError {
    case missingVideoTrack
    case invalidRange
    case cannotCreateExporter

    public var errorDescription: String? {
        switch self {
        case .missingVideoTrack: "A video track required for the partial Retake is missing."
        case .invalidRange: "The selected Retake frame range is outside the Shot."
        case .cannotCreateExporter: "The partial Retake could not be assembled."
        }
    }
}

public struct VideoRangePatcher: Sendable {
    public init() {}

    public func framePNG(from videoURL: URL, atFrame frame: Int, frameRate: FrameRate) async throws -> Data {
        let asset = AVURLAsset(url: videoURL)
        guard !(try await asset.loadTracks(withMediaType: .video)).isEmpty else { throw VideoRangePatchError.missingVideoTrack }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let time = CMTime(seconds: Double(frame) / frameRate.value, preferredTimescale: 60_000)
        let (image, _) = try await generator.image(at: time)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw VideoRangePatchError.cannotCreateExporter
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw VideoRangePatchError.cannotCreateExporter }
        return data as Data
    }

    public func replacing(_ range: FrameRange, in originalURL: URL, with replacementURL: URL, frameRate: FrameRate, outputURL: URL) async throws {
        let original = AVURLAsset(url: originalURL)
        let replacement = AVURLAsset(url: replacementURL)
        guard let originalVideo = try await original.loadTracks(withMediaType: .video).first,
              let replacementVideo = try await replacement.loadTracks(withMediaType: .video).first else {
            throw VideoRangePatchError.missingVideoTrack
        }
        let originalDuration = try await original.load(.duration)
        let start = CMTime(seconds: Double(range.start) / frameRate.value, preferredTimescale: 60_000)
        let requestedDuration = CMTime(seconds: Double(range.frameCount) / frameRate.value, preferredTimescale: 60_000)
        guard start >= .zero, start < originalDuration, start + requestedDuration <= originalDuration + CMTime(value: 1, timescale: 600) else {
            throw VideoRangePatchError.invalidRange
        }

        let composition = AVMutableComposition()
        guard let outputVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw VideoRangePatchError.cannotCreateExporter
        }
        if start > .zero { try outputVideo.insertTimeRange(.init(start: .zero, duration: start), of: originalVideo, at: .zero) }
        let replacementDuration = try await replacement.load(.duration)
        let insertedDuration = min(replacementDuration, requestedDuration)
        try outputVideo.insertTimeRange(.init(start: .zero, duration: insertedDuration), of: replacementVideo, at: start)
        if insertedDuration != requestedDuration {
            outputVideo.scaleTimeRange(.init(start: start, duration: insertedDuration), toDuration: requestedDuration)
        }
        let suffixStart = start + requestedDuration
        if suffixStart < originalDuration {
            try outputVideo.insertTimeRange(.init(start: suffixStart, duration: originalDuration - suffixStart), of: originalVideo, at: suffixStart)
        }
        outputVideo.preferredTransform = try await originalVideo.load(.preferredTransform)

        if let originalAudio = try await original.loadTracks(withMediaType: .audio).first,
           let outputAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try outputAudio.insertTimeRange(.init(start: .zero, duration: originalDuration), of: originalAudio, at: .zero)
        }

        try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: outputURL)
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHEVCHighestQuality) else {
            throw VideoRangePatchError.cannotCreateExporter
        }
        try await exporter.export(to: outputURL, as: .mov)
    }
}
