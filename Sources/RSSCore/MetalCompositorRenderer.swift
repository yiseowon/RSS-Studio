import AVFoundation
import CoreImage
import Foundation
import Metal

public enum CompositeRenderError: LocalizedError {
    case unreadableAsset(String)
    case cannotStartEncoding(String)
    case cannotAppendFrame(Int)

    public var errorDescription: String? {
        switch self {
        case .unreadableAsset(let name): "Could not decode image asset: \(name)"
        case .cannotStartEncoding(let reason): "Could not start video encoding: \(reason)"
        case .cannotAppendFrame(let frame): "Could not encode frame \(frame)."
        }
    }
}

public struct MetalCompositorRenderer: ShotRenderer {
    public let id = "local.metal-compositor"
    public let displayName = "Metal Layer Compositor"
    public let capabilities: Set<RendererCapability> = [.deterministicLayers]

    public init() {}

    public func canRender(_ request: RenderRequest) async -> Bool {
        guard let shot = request.project.shots.first(where: { $0.id == request.shotID }) else { return false }
        return shot.layers.filter(\.isVisible).allSatisfy { layer in
            guard let source = layer.source else { return true }
            return request.data(for: source) != nil
        }
    }

    public func render(_ request: RenderRequest) async throws -> RenderResult {
        let video = try await cancellableWorker {
            try Self.renderSynchronously(request)
        }
        return try await Self.muxAudioIfNeeded(video, request: request)
    }

    static func compositeFrame(_ request: RenderRequest, frameNumber: Int) throws -> CIImage {
        let plan = try RenderPlanCompiler().compile(request)
        let shot = renderShot(from: plan)
        let canvas = plan.canvas
        let bounds = CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height)
        var imageCache: [String: CIImage] = [:]
        return try composite(shot: shot, frameNumber: frameNumber, request: request, bounds: bounds, imageCache: &imageCache)
    }

    private static func renderSynchronously(_ request: RenderRequest) throws -> RenderResult {
        let clock = ContinuousClock()
        let started = clock.now
        let plan = try RenderPlanCompiler().compile(request)
        let shot = renderShot(from: plan)
        let canvas = plan.canvas
        let bounds = CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height)
        let context = MTLCreateSystemDefaultDevice().map(CIContext.init(mtlDevice:)) ?? CIContext()

        try FileManager.default.createDirectory(at: request.outputDirectory, withIntermediateDirectories: true)
        let output = request.outputDirectory.appending(path: "\(request.shotID)-\(request.quality.rawValue)-\(UUID()).mov")
        let writer = try AVAssetWriter(outputURL: output, fileType: .mov)
        let bitRate = request.quality == .preview ? 4_000_000 : 16_000_000
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: canvas.width,
            AVVideoHeightKey: canvas.height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitRate]
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: canvas.width,
            kCVPixelBufferHeightKey as String: canvas.height,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])
        guard writer.canAdd(input) else { throw CompositeRenderError.cannotStartEncoding("Unsupported output settings") }
        writer.add(input)
        guard writer.startWriting() else {
            throw CompositeRenderError.cannotStartEncoding(writer.error?.localizedDescription ?? "Unknown error")
        }
        writer.startSession(atSourceTime: .zero)
        defer { if writer.status == .writing { writer.cancelWriting() } }
        guard let pool = adaptor.pixelBufferPool else { throw CompositeRenderError.cannotStartEncoding("No pixel buffer pool") }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        var imageCache: [String: CIImage] = [:]

        for frameNumber in 0..<shot.frameCount {
            try Task.checkCancellation()
            while !input.isReadyForMoreMediaData {
                try Task.checkCancellation()
                guard writer.status == .writing else { throw CompositeRenderError.cannotStartEncoding(writer.error?.localizedDescription ?? "Encoder stopped") }
                Thread.sleep(forTimeInterval: 0.001)
            }
            var buffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer else {
                throw CompositeRenderError.cannotAppendFrame(frameNumber)
            }
            let frame = try composite(shot: shot, frameNumber: frameNumber, request: request, bounds: bounds, imageCache: &imageCache)
            context.render(frame, to: buffer, bounds: bounds, colorSpace: colorSpace)
            let time = CMTime(value: Int64(frameNumber * request.project.frameRate.denominator), timescale: Int32(request.project.frameRate.numerator))
            guard adaptor.append(buffer, withPresentationTime: time) else {
                throw CompositeRenderError.cannotAppendFrame(frameNumber)
            }
        }
        let endTime = CMTime(value: Int64(shot.frameCount * request.project.frameRate.denominator), timescale: Int32(request.project.frameRate.numerator))
        writer.endSession(atSourceTime: endTime)
        input.markAsFinished()
        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting { semaphore.signal() }
        while semaphore.wait(timeout: .now() + 0.1) == .timedOut {
            try Task.checkCancellation()
        }
        guard writer.status == .completed else {
            throw CompositeRenderError.cannotStartEncoding(writer.error?.localizedDescription ?? "Encoding failed")
        }
        return RenderResult(rendererID: "local.metal-compositor", outputURL: output, elapsed: started.duration(to: clock.now))
    }

    private static func renderShot(from plan: RenderPlan) -> Shot {
        Shot(id: plan.shotID, name: "Render", frameCount: plan.frameCount, layers: plan.layers.map(\.layer), tracks: plan.tracks, xSheet: plan.xSheet, constraints: plan.constraints, audioClips: plan.audioClips, dialogueCues: plan.dialogueCues)
    }

    static func muxAudioIfNeeded(_ video: RenderResult, request: RenderRequest) async throws -> RenderResult {
        let plan = try RenderPlanCompiler().compile(request)
        let clips = plan.audioClips.filter { !$0.isMuted }
        guard !clips.isEmpty else { return video }
        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: video.outputURL)
        let videoDuration = try await videoAsset.load(.duration)
        guard let sourceVideo = try await videoAsset.loadTracks(withMediaType: .video).first,
              let targetVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { return video }
        try targetVideo.insertTimeRange(CMTimeRange(start: .zero, duration: videoDuration), of: sourceVideo, at: .zero)
        targetVideo.preferredTransform = try await sourceVideo.load(.preferredTransform)

        var mixParameters: [AVMutableAudioMixInputParameters] = []
        var temporaryAudio: [URL] = []
        defer { for url in temporaryAudio { try? FileManager.default.removeItem(at: url) } }
        for clip in clips {
            guard let data = request.data(for: clip.source) else { continue }
            let suffix = URL(filePath: clip.source.relativePath).pathExtension
            let temporary = request.outputDirectory.appending(path: "\(UUID()).\(suffix.isEmpty ? "audio" : suffix)")
            try data.write(to: temporary, options: .atomic)
            temporaryAudio.append(temporary)
            let asset = AVURLAsset(url: temporary)
            guard let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first,
                  let targetAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            let assetDuration = try await asset.load(.duration)
            let desired = CMTime(seconds: Double(clip.frameCount) / plan.frameRate.value, preferredTimescale: 600)
            let duration = CMTimeMinimum(assetDuration, desired)
            let start = CMTime(seconds: Double(clip.startFrame) / plan.frameRate.value, preferredTimescale: 600)
            try targetAudio.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceAudio, at: start)
            let parameters = AVMutableAudioMixInputParameters(track: targetAudio)
            parameters.setVolume(Float(clip.gain), at: start)
            mixParameters.append(parameters)
        }
        guard !mixParameters.isEmpty else { return video }
        let output = request.outputDirectory.appending(path: "\(request.shotID)-\(request.quality.rawValue)-\(UUID())-audio.mov")
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw CompositeRenderError.cannotStartEncoding("Could not create audio exporter")
        }
        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = mixParameters
        exporter.audioMix = audioMix
        try await exporter.export(to: output, as: .mov)
        try? FileManager.default.removeItem(at: video.outputURL)
        return RenderResult(rendererID: video.rendererID, outputURL: output, elapsed: video.elapsed, finisherID: video.finisherID)
    }

    private static func composite(shot: Shot, frameNumber: Int, request: RenderRequest, bounds: CGRect, imageCache: inout [String: CIImage]) throws -> CIImage {
        var result = CIImage(color: .black).cropped(to: bounds)
        for layer in shot.layers.reversed() where layer.isVisible {
            guard let source = shot.xSheet.drawing(for: layer.id, at: frameNumber) ?? layer.source else { continue }
            let assetName = URL(filePath: source.relativePath).lastPathComponent
            if imageCache[assetName] == nil, let data = request.data(for: source) {
                imageCache[assetName] = CIImage(data: data)
            }
            guard var image = imageCache[assetName] else {
                throw CompositeRenderError.unreadableAsset(source.name)
            }
            if let mask = layer.mask, let maskData = request.data(for: mask), let maskImage = CIImage(data: maskData) {
                image = image.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: CIImage(color: .clear).cropped(to: image.extent),
                    kCIInputMaskImageKey: maskImage
                ])
            }
            image = image.transformed(by: .init(translationX: -image.extent.minX, y: -image.extent.minY))
            let scale = min(bounds.width / image.extent.width, bounds.height / image.extent.height)
            image = image.transformed(by: .init(scaleX: scale, y: scale))
            image = image.transformed(by: .init(
                translationX: (bounds.width - image.extent.width) / 2,
                y: (bounds.height - image.extent.height) / 2
            ))
            let track = shot.tracks.first {
                if case .layer(let id) = $0.target { return id == layer.id }
                return false
            }
            let values = track?.values(at: frameNumber) ?? [:]
            let center = CGPoint(x: image.extent.midX, y: image.extent.midY)
            let animatedScale = values["scale"] ?? 1
            let radians = (values["rotation"] ?? 0) * .pi / 180
            image = image.transformed(by: .init(translationX: -center.x, y: -center.y))
                .transformed(by: .init(rotationAngle: radians).scaledBy(x: animatedScale, y: animatedScale))
                .transformed(by: .init(translationX: center.x + (values["x"] ?? 0), y: center.y + (values["y"] ?? 0)))
            let opacity = layer.opacity * (values["opacity"] ?? 1)
            if opacity < 1 {
                image = image.applyingFilter("CIColorMatrix", parameters: [
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)
                ])
            }
            result = image.composited(over: result)
        }
        let camera = shot.tracks.first { $0.target == .camera }?.values(at: frameNumber) ?? [:]
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let zoom = max(camera["zoom"] ?? 1, 0.01)
        let rotation = (camera["rotation"] ?? 0) * .pi / 180
        result = result.transformed(by: .init(translationX: -center.x, y: -center.y))
            .transformed(by: .init(rotationAngle: rotation).scaledBy(x: zoom, y: zoom))
            .transformed(by: .init(
                translationX: center.x - (camera["x"] ?? 0),
                y: center.y - (camera["y"] ?? 0)
            ))
        return result.composited(over: CIImage(color: .black).cropped(to: bounds)).cropped(to: bounds)
    }
}
