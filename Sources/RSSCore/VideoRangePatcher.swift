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

public struct PatchContinuityReport: Codable, Hashable, Sendable {
    public var entryChange: Double?
    public var exitChange: Double?

    public init(entryChange: Double?, exitChange: Double?) {
        self.entryChange = entryChange
        self.exitChange = exitChange
    }

    public var hasVisibleSeam: Bool { [entryChange, exitChange].compactMap { $0 }.contains { $0 > 0.08 } }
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
        guard range.start >= 0, range.end >= range.start, range.end < Int.max else { throw VideoRangePatchError.invalidRange }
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
        let originalSize = try await originalVideo.load(.naturalSize)
        let originalTransform = try await originalVideo.load(.preferredTransform)
        let bounds = CGRect(origin: .zero, size: originalSize).applying(originalTransform)
        let target = CGSize(width: abs(bounds.width), height: abs(bounds.height))
        var instructions: [AVMutableVideoCompositionInstruction] = []
        for (source, interval) in [
            (originalVideo, CMTimeRange(start: .zero, duration: start)),
            (replacementVideo, CMTimeRange(start: start, duration: requestedDuration)),
            (originalVideo, CMTimeRange(start: suffixStart, duration: max(.zero, originalDuration - suffixStart)))
        ] where interval.duration > .zero {
            let size = try await source.load(.naturalSize)
            let preferred = try await source.load(.preferredTransform)
            let rect = CGRect(origin: .zero, size: size).applying(preferred)
            let scale = min(target.width / rect.width, target.height / rect.height)
            let transform = preferred.concatenating(CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: (target.width - rect.width * scale) / 2, y: (target.height - rect.height * scale) / 2))
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: outputVideo)
            layer.setTransform(transform, at: interval.start)
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = interval
            instruction.layerInstructions = [layer]
            instructions.append(instruction)
        }
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = target
        videoComposition.frameDuration = CMTime(value: Int64(frameRate.denominator), timescale: Int32(frameRate.numerator))
        videoComposition.instructions = instructions
        exporter.videoComposition = videoComposition
        try await exporter.export(to: outputURL, as: .mov)
    }

    public func continuity(in videoURL: URL, around range: FrameRange, frameRate: FrameRate, totalFrames: Int) async throws -> PatchContinuityReport {
        let asset = AVURLAsset(url: videoURL)
        guard !(try await asset.loadTracks(withMediaType: .video)).isEmpty else { throw VideoRangePatchError.missingVideoTrack }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        func difference(_ firstFrame: Int, _ secondFrame: Int) async throws -> Double {
            let firstTime = CMTime(seconds: Double(firstFrame) / frameRate.value, preferredTimescale: 60_000)
            let secondTime = CMTime(seconds: Double(secondFrame) / frameRate.value, preferredTimescale: 60_000)
            let first = try await generator.image(at: firstTime).image
            let second = try await generator.image(at: secondTime).image
            return Self.imageDifference(first, second)
        }

        let entry = range.start > 0 ? try await difference(range.start - 1, range.start) : nil
        let exit = range.end + 1 < totalFrames ? try await difference(range.end, range.end + 1) : nil
        return PatchContinuityReport(entryChange: entry, exitChange: exit)
    }

    private static func imageDifference(_ first: CGImage, _ second: CGImage) -> Double {
        func grid(_ image: CGImage) -> [Double] {
            let width = 32, height = 18
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            guard let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            var result: [Double] = []
            result.reserveCapacity(width * height)
            for index in stride(from: 0, to: bytes.count, by: 4) {
                let red = Double(bytes[index])
                let green = Double(bytes[index + 1])
                let blue = Double(bytes[index + 2])
                result.append((0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255)
            }
            return result
        }
        let firstGrid = grid(first), secondGrid = grid(second)
        guard !firstGrid.isEmpty, firstGrid.count == secondGrid.count else { return 0 }
        return zip(firstGrid, secondGrid).reduce(0) { sum, pair in sum + abs(pair.0 - pair.1) } / Double(firstGrid.count)
    }
}
