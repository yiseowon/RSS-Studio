import AVFoundation
import CoreVideo
import Foundation

public struct VideoQualityReport: Codable, Hashable, Sendable {
    public var sampledFrames: Int
    public var averageFrameChange: Double
    public var stillFrameRatio: Double
    public var brightnessJumpCount: Int
    public var compositionDrift: Double?
    public var subjectDrift: Double?
    public var issueFrames: [Int]?

    public init(sampledFrames: Int, averageFrameChange: Double, stillFrameRatio: Double, brightnessJumpCount: Int, compositionDrift: Double? = nil, subjectDrift: Double? = nil, issueFrames: [Int]? = nil) {
        self.sampledFrames = sampledFrames
        self.averageFrameChange = averageFrameChange
        self.stillFrameRatio = stillFrameRatio
        self.brightnessJumpCount = brightnessJumpCount
        self.compositionDrift = compositionDrift
        self.subjectDrift = subjectDrift
        self.issueFrames = issueFrames
    }

    public var hasVisibleMotion: Bool { sampledFrames > 1 && averageFrameChange >= 0.006 && stillFrameRatio < 0.9 }
    public var hasFlickerRisk: Bool { brightnessJumpCount > max(1, sampledFrames / 8) }

    public func hasVisibleMotion(for standard: TakeQualityStandard) -> Bool {
        sampledFrames > 1 && averageFrameChange >= standard.minimumFrameChange && stillFrameRatio < standard.maximumStillRatio
    }

    public func hasFlickerRisk(for standard: TakeQualityStandard) -> Bool {
        brightnessJumpCount > standard.maximumBrightnessJumps
    }

    public func hasCompositionDrift(for standard: TakeQualityStandard) -> Bool {
        compositionDrift.map { $0 > standard.maximumCompositionDrift } ?? false
    }

    public func hasSubjectDrift(for standard: TakeQualityStandard) -> Bool {
        subjectDrift.map { $0 > standard.maximumSubjectDrift } ?? false
    }

    public func passes(_ standard: TakeQualityStandard, allowsCompositionChange: Bool = false) -> Bool {
        hasVisibleMotion(for: standard) && !hasFlickerRisk(for: standard)
            && (allowsCompositionChange || !hasCompositionDrift(for: standard))
            && !hasSubjectDrift(for: standard)
    }
}

public enum VideoQualityAnalyzerError: LocalizedError {
    case missingVideoTrack, unreadableVideo
    public var errorDescription: String? {
        switch self {
        case .missingVideoTrack: "The Take has no readable video track."
        case .unreadableVideo: "The Take could not be decoded for motion analysis."
        }
    }
}

public struct VideoQualityAnalyzer: Sendable {
    public init() {}

    public func analyze(_ url: URL, maximumSamples: Int = 24) async throws -> VideoQualityReport {
        try await Task.detached(priority: .utility) {
            let asset = AVURLAsset(url: url)
            guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw VideoQualityAnalyzerError.missingVideoTrack }
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else { throw VideoQualityAnalyzerError.unreadableVideo }
            reader.add(output)
            guard reader.startReading() else { throw reader.error ?? VideoQualityAnalyzerError.unreadableVideo }
            let nominalRate = max(try await track.load(.nominalFrameRate), 1)
            let duration = try await asset.load(.duration).seconds
            let interval = max(Int(duration * Double(nominalRate)) / max(maximumSamples, 2), 1)
            var frameIndex = 0
            var samples: [[Double]] = []
            var sampleFrames: [Int] = []
            while let sample = output.copyNextSampleBuffer() {
                if frameIndex % interval == 0, let buffer = CMSampleBufferGetImageBuffer(sample) {
                    samples.append(Self.luminanceGrid(buffer))
                    sampleFrames.append(frameIndex)
                    if samples.count >= maximumSamples { break }
                }
                frameIndex += 1
            }
            guard samples.count > 1 else { throw VideoQualityAnalyzerError.unreadableVideo }
            return Self.analyze(luminanceSamples: samples, frameIndices: sampleFrames)
        }.value
    }

    public static func analyze(luminanceSamples: [[Double]], frameIndices: [Int]? = nil) -> VideoQualityReport {
        guard luminanceSamples.count > 1 else { return .init(sampledFrames: luminanceSamples.count, averageFrameChange: 0, stillFrameRatio: 1, brightnessJumpCount: 0) }
        var changes: [Double] = []
        var jumps = 0
        var issues: [Int] = []
        for (offset, pair) in zip(luminanceSamples, luminanceSamples.dropFirst()).enumerated() {
            let (first, second) = pair
            let count = min(first.count, second.count)
            guard count > 0 else { continue }
            let change = zip(first.prefix(count), second.prefix(count)).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(count)
            changes.append(change)
            let firstMean = first.prefix(count).reduce(0, +) / Double(count)
            let secondMean = second.prefix(count).reduce(0, +) / Double(count)
            let brightnessChange = abs(firstMean - secondMean)
            if brightnessChange > 0.12 { jumps += 1 }
            if brightnessChange > 0.12 || change > 0.25 {
                issues.append(frameIndices?.indices.contains(offset + 1) == true ? frameIndices![offset + 1] : offset + 1)
            }
        }
        let average = changes.isEmpty ? 0 : changes.reduce(0, +) / Double(changes.count)
        let still = changes.isEmpty ? 1 : Double(changes.filter { $0 < 0.006 }.count) / Double(changes.count)
        let first = luminanceSamples.first ?? []
        let last = luminanceSamples.last ?? []
        let composition = macroDifference(first, last)
        let count = min(first.count, last.count)
        let start = count / 4, end = count * 3 / 4
        let subject = start < end ? meanDifference(Array(first[start..<end]), Array(last[start..<end])) : 0
        return .init(sampledFrames: luminanceSamples.count, averageFrameChange: average, stillFrameRatio: still, brightnessJumpCount: jumps, compositionDrift: composition, subjectDrift: subject, issueFrames: issues)
    }

    private static func meanDifference(_ first: [Double], _ second: [Double]) -> Double {
        let count = min(first.count, second.count)
        guard count > 0 else { return 0 }
        return zip(first.prefix(count), second.prefix(count)).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(count)
    }

    private static func macroDifference(_ first: [Double], _ second: [Double]) -> Double {
        let count = min(first.count, second.count)
        guard count > 0 else { return 0 }
        let blockSize = max(count / 36, 1)
        let firstBlocks = stride(from: 0, to: count, by: blockSize).map { start in
            let end = min(start + blockSize, count)
            return first[start..<end].reduce(0, +) / Double(end - start)
        }
        let secondBlocks = stride(from: 0, to: count, by: blockSize).map { start in
            let end = min(start + blockSize, count)
            return second[start..<end].reduce(0, +) / Double(end - start)
        }
        return meanDifference(firstBlocks, secondBlocks)
    }

    private static func luminanceGrid(_ buffer: CVPixelBuffer) -> [Double] {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return [] }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        let columns = min(width, 32), rows = min(height, 18)
        return (0..<rows).flatMap { row in
            (0..<columns).map { column in
                let pixel = bytes + (row * height / rows) * bytesPerRow + (column * width / columns) * 4
                return (0.0722 * Double(pixel[0]) + 0.7152 * Double(pixel[1]) + 0.2126 * Double(pixel[2])) / 255
            }
        }
    }
}
