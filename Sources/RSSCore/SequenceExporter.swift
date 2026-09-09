import AVFoundation
import Foundation

public enum SequenceExportError: LocalizedError {
    case noShots
    case missingPromotedTake(String)
    case missingOutput(String)
    case unreadableVideo(String)
    case cannotCreateExporter

    public var errorDescription: String? {
        switch self {
        case .noShots: "The project has no shots."
        case .missingPromotedTake(let shot): "Promote a completed take for \(shot) before exporting the sequence."
        case .missingOutput(let shot): "The promoted take for \(shot) has no output file."
        case .unreadableVideo(let shot): "The promoted take for \(shot) is not a readable video."
        case .cannotCreateExporter: "Could not create the sequence exporter."
        }
    }
}

public struct SequenceExporter: Sendable {
    public init() {}

    public func export(_ project: RSSProject, to outputURL: URL) async throws {
        try project.validate()
        guard !project.shots.isEmpty else { throw SequenceExportError.noShots }
        let composition = AVMutableComposition()
        guard let compositionVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw SequenceExportError.cannotCreateExporter
        }
        let compositionAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var cursor = CMTime.zero
        var instructions: [AVMutableVideoCompositionInstruction] = []

        for shot in project.shots {
            try Task.checkCancellation()
            guard let take = shot.takes.first(where: { $0.isPromoted && $0.status == .completed }) else {
                throw SequenceExportError.missingPromotedTake(shot.name)
            }
            guard let path = take.outputRelativePath else { throw SequenceExportError.missingOutput(shot.name) }
            let asset = AVURLAsset(url: URL(filePath: path))
            let availableDuration = try await asset.load(.duration)
            let duration = CMTime(seconds: Double(shot.frameCount) / project.frameRate.value, preferredTimescale: 60000)
            guard availableDuration.seconds.isFinite, availableDuration.seconds + 1 / project.frameRate.value >= duration.seconds else {
                throw SequenceExportError.unreadableVideo("\(shot.name) (Take is shorter than the current Shot; render it again)")
            }
            guard let video = try await asset.loadTracks(withMediaType: .video).first else {
                throw SequenceExportError.unreadableVideo(shot.name)
            }
            try compositionVideo.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: video, at: cursor)
            let naturalSize = try await video.load(.naturalSize)
            let preferred = try await video.load(.preferredTransform)
            let rect = CGRect(origin: .zero, size: naturalSize).applying(preferred)
            let target = CGSize(width: project.canvas.width, height: project.canvas.height)
            let scale = min(target.width / rect.width, target.height / rect.height)
            let transform = preferred.concatenating(CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: (target.width - rect.width * scale) / 2, y: (target.height - rect.height * scale) / 2))
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: compositionVideo)
            layer.setTransform(transform, at: cursor)
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: cursor, duration: duration)
            instruction.layerInstructions = [layer]
            instructions.append(instruction)
            if let audio = try await asset.loadTracks(withMediaType: .audio).first {
                try compositionAudio?.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: audio, at: cursor)
            }
            cursor = cursor + duration
        }

        try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let compositionAudio, compositionAudio.segments.isEmpty { composition.removeTrack(compositionAudio) }
        try? FileManager.default.removeItem(at: outputURL)
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHEVCHighestQuality) else {
            throw SequenceExportError.cannotCreateExporter
        }
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = CGSize(width: project.canvas.width, height: project.canvas.height)
        videoComposition.frameDuration = CMTime(value: Int64(project.frameRate.denominator), timescale: Int32(project.frameRate.numerator))
        videoComposition.instructions = instructions
        exporter.videoComposition = videoComposition
        try await exporter.export(to: outputURL, as: .mov)
    }
}
