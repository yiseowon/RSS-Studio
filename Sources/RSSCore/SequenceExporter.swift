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
        guard !project.shots.isEmpty else { throw SequenceExportError.noShots }
        let composition = AVMutableComposition()
        guard let compositionVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw SequenceExportError.cannotCreateExporter
        }
        let compositionAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var cursor = CMTime.zero

        for shot in project.shots {
            guard let take = shot.takes.first(where: { $0.isPromoted && $0.status == .completed }) else {
                throw SequenceExportError.missingPromotedTake(shot.name)
            }
            guard let path = take.outputRelativePath else { throw SequenceExportError.missingOutput(shot.name) }
            let asset = AVURLAsset(url: URL(filePath: path))
            let duration = try await asset.load(.duration)
            guard let video = try await asset.loadTracks(withMediaType: .video).first else {
                throw SequenceExportError.unreadableVideo(shot.name)
            }
            try compositionVideo.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: video, at: cursor)
            if cursor == .zero { compositionVideo.preferredTransform = try await video.load(.preferredTransform) }
            if let audio = try await asset.loadTracks(withMediaType: .audio).first {
                try compositionAudio?.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: audio, at: cursor)
            }
            cursor = cursor + duration
        }

        try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: outputURL)
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            throw SequenceExportError.cannotCreateExporter
        }
        try await exporter.export(to: outputURL, as: .mov)
    }
}
