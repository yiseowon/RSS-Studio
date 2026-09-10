import Foundation
import CoreGraphics
import ImageIO
import CoreImage

public enum LTXRenderError: LocalizedError {
    case missingSource
    case emptyPrompt
    case processFailed(Int32, String)
    case missingOutput

    public var errorDescription: String? {
        switch self {
        case .missingSource: "LTX requires a visible source image layer."
        case .emptyPrompt: "Enter a motion prompt for the shot."
        case .processFailed(_, let message) where message.contains("ffmpeg not found"):
            "Video tools were not available to LTX. Restart RSS Studio and retry the Take."
        case .processFailed(let status, let message):
            "LTX stopped with status \(status): \(message.split(separator: "\n").last.map(String.init) ?? "Unknown error")"
        case .missingOutput: "LTX did not produce a video."
        }
    }
}

public struct LTXVideoRuntime: Equatable, Sendable {
    public var executableURL: URL
    public var modelURL: URL
    public var ffmpegURL: URL
    public var gemmaCacheURL: URL

    public init(executableURL: URL, modelURL: URL, ffmpegURL: URL, gemmaCacheURL: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".cache/huggingface/hub/models--mlx-community--gemma-3-12b-it-4bit")) {
        self.executableURL = executableURL
        self.modelURL = modelURL
        self.ffmpegURL = ffmpegURL
        self.gemmaCacheURL = gemmaCacheURL
    }

    public var isReady: Bool {
        FileManager.default.isExecutableFile(atPath: executableURL.path)
            && FileManager.default.isExecutableFile(atPath: ffmpegURL.path)
            && FileManager.default.fileExists(atPath: modelURL.appending(path: "transformer-distilled.safetensors").path)
            && FileManager.default.fileExists(atPath: modelURL.appending(path: "spatial_upscaler_x2_v1_1.safetensors").path)
            && FileManager.default.fileExists(atPath: gemmaCacheURL.path)
    }

    public static func resolve(environment: [String: String] = ProcessInfo.processInfo.environment, applicationSupport: URL? = nil, developmentRoot: URL? = nil) -> Self {
        let support = applicationSupport ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let installedRoot = support.appending(path: "RSS Studio/Backends/LTX25MLX")
        let ffmpeg = environment["RSS_FFMPEG"].map { URL(filePath: $0) } ?? URL(filePath: "/opt/homebrew/bin/ffmpeg")
        let gemma = environment["RSS_LTX_GEMMA_CACHE"].map { URL(filePath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".cache/huggingface/hub/models--mlx-community--gemma-3-12b-it-4bit")
        let installed = Self(executableURL: installedRoot.appending(path: ".venv/bin/ltx-2-mlx"), modelURL: installedRoot.appending(path: "model"), ffmpegURL: ffmpeg, gemmaCacheURL: gemma)
        let development = developmentRoot.map {
            Self(executableURL: $0.appending(path: "work/ltx-venv/bin/ltx-2-mlx"), modelURL: $0.appending(path: "work/models/ltx-2.5-q4"), ffmpegURL: ffmpeg, gemmaCacheURL: gemma)
        }
        let fallback = installed.isReady ? installed : development.flatMap { $0.isReady ? $0 : nil } ?? installed
        return Self(
            executableURL: environment["RSS_LTX_EXECUTABLE"].map { URL(filePath: $0) } ?? fallback.executableURL,
            modelURL: environment["RSS_LTX_MODEL"].map { URL(filePath: $0) } ?? fallback.modelURL,
            ffmpegURL: ffmpeg,
            gemmaCacheURL: gemma
        )
    }
}

public struct LTXVideoRenderer: ShotRenderer {
    public let id = "local.ltx-2.5-mlx"
    public let displayName = "LTX 2.5 MLX"
    public let capabilities: Set<RendererCapability> = [.videoGeneration]
    public var runtime: LTXVideoRuntime
    public var finalFinisher: any VideoFinisher

    public init(runtime: LTXVideoRuntime, finalFinisher: (any VideoFinisher)? = nil) {
        self.runtime = runtime
        self.finalFinisher = finalFinisher ?? LanczosVideoFinisher(ffmpegURL: runtime.ffmpegURL)
    }

    public func canRender(_ request: RenderRequest) async -> Bool {
        guard runtime.isReady, let shot = request.project.shots.first(where: { $0.id == request.shotID }) else { return false }
        return !shot.motionPrompt.isEmpty && shot.layers.contains { $0.isVisible && $0.source.flatMap(request.data(for:)) != nil }
    }

    public func render(_ request: RenderRequest) async throws -> RenderResult {
        let result = try await cancellableWorker { try run(request) }
        return try await MetalCompositorRenderer.muxAudioIfNeeded(result, request: request)
    }

    private func run(_ request: RenderRequest) throws -> RenderResult {
        let clock = ContinuousClock()
        let started = clock.now
        request.progress?(.init(0.03, "Preparing source frame"))
        guard let shot = request.project.shots.first(where: { $0.id == request.shotID }) else { throw RenderError.shotNotFound(request.shotID) }
        guard !shot.motionPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw LTXRenderError.emptyPrompt }
        try Self.validateSupportedControls(shot)
        guard shot.layers.contains(where: { $0.isVisible && $0.source != nil }) else { throw LTXRenderError.missingSource }
        let frame = try MetalCompositorRenderer.compositeFrame(request, frameNumber: 0)
        guard let data = CIContext().pngRepresentation(of: frame, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()) else { throw LTXRenderError.missingSource }
        let job = request.outputDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: job, withIntermediateDirectories: true)
        let input = job.appending(path: "first-frame.png")
        let endingInput = job.appending(path: "end-frame.png")
        let raw = job.appending(path: "generated.mp4")
        let output = job.appending(path: "take.mov")
        defer {
            try? FileManager.default.removeItem(at: input)
            try? FileManager.default.removeItem(at: endingInput)
            try? FileManager.default.removeItem(at: raw)
            if !FileManager.default.fileExists(atPath: output.path) {
                try? FileManager.default.removeItem(at: job)
            }
        }
        let targetFrames = shot.frameCount
        let generatedFrames = Int(ceil(Double(max(targetFrames - 1, 0)) / 8)) * 8 + 1
        let preview = request.quality == .preview
        let canvas = request.project.canvas
        let scale = Double(preview ? 512 : 1024) / Double(max(canvas.width, canvas.height))
        let size = (max(64, Int((Double(canvas.width) * scale / 64).rounded()) * 64), max(64, Int((Double(canvas.height) * scale / 64).rounded()) * 64))
        try Self.writeFittedPNG(data, to: input, width: size.0, height: size.1)
        request.progress?(.init(0.12, "Generating motion with LTX 2.5"))
        let prompt = Self.composedPrompt(for: shot, project: request.project)
        let steps = Self.steps(for: shot.motionQuality)
        var arguments = ["generate", "--model", runtime.modelURL.path, "--distilled", "--stage1-steps", "\(steps.0)", "--stage2-steps", "\(steps.1)", "--image", input.path, "0", "0.9", "--prompt", prompt, "--width", "\(size.0)", "--height", "\(size.1)", "--frames", "\(generatedFrames)", "--frame-rate", "\(request.project.frameRate.value)", "--seed", "\(shot.motionSeed)", "--low-ram", "--quiet", "--output", raw.path]
        if let endingFrame = request.endingFrameData {
            try Self.writeFittedPNG(endingFrame, to: endingInput, width: size.0, height: size.1)
            arguments += ["--image", endingInput.path, "\(targetFrames - 1)", "1.0"]
        }
        try execute(runtime.executableURL, arguments)
        request.progress?(.init(0.86, preview ? "Encoding preview movie" : "Starting final finishing"))
        let duration = Double(targetFrames) / request.project.frameRate.value
        var finisherID: String?
        if preview {
            let finish = ["-y", "-i", raw.path, "-t", "\(duration)", "-c:v", "hevc_videotoolbox", "-tag:v", "hvc1", "-an", output.path]
            try execute(runtime.ffmpegURL, finish)
        } else {
            let finishRequest = VideoFinishRequest(inputURL: raw, outputURL: output, canvas: request.project.canvas, frameRate: request.project.frameRate.value) { progress in
                request.progress?(.init(0.86 + progress.fraction * 0.10, progress.stage))
            }
            try finalFinisher.finish(finishRequest)
            finisherID = finalFinisher.id
        }
        request.progress?(.init(0.96, "Finalizing Take"))
        guard FileManager.default.fileExists(atPath: output.path) else { throw LTXRenderError.missingOutput }
        return RenderResult(rendererID: id, outputURL: output, elapsed: started.duration(to: clock.now), finisherID: finisherID)
    }

    static func steps(for quality: VideoGenerationQuality) -> (Int, Int) {
        switch quality {
        case .fast: (4, 2)
        case .balanced: (8, 3)
        case .high: (12, 5)
        }
    }

    static func validateSupportedControls(_ shot: Shot) throws {
        if shot.layers.contains(where: { $0.isVisible && $0.source != nil && ($0.lockPolicy == .hardPixel || $0.lockPolicy == .layer) }) {
            throw RenderError.unsupportedRequest("LTX cannot preserve exact layer pixels during generation. Use the layer renderer for pixel locks, or explicitly change the image layer to IDENTITY or STYLE before generating motion.")
        }
        if shot.tracks.contains(where: { $0.keyframes.count > 1 }) || !shot.xSheet.exposures.isEmpty || shot.dialogueCues.contains(where: { !$0.visemes.isEmpty }) {
            throw RenderError.unsupportedRequest("LTX currently supports a composed first frame, motion directions, and prompt-guided contact. Animated tracks, exposure timing, and viseme timing require a renderer that supports those controls; they will not be silently discarded.")
        }
        if shot.layers.contains(where: { $0.isVisible && $0.depth != nil }) {
            throw RenderError.unsupportedRequest("LTX 2.5 does not consume the attached depth map. Remove Depth for this motion render or choose a renderer that declares Depth support.")
        }
    }

    static func composedPrompt(for shot: Shot, project: RSSProject) -> String {
        let motion = shot.motionPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerMotion = motion.lowercased()
        let requestsTravel = ["walk", "run", "step", "move forward", "걷", "뛰", "달리", "이동"].contains { lowerMotion.contains($0) }
        let strictIdentity = shot.layers.contains { $0.isVisible && [.hardPixel, .layer, .identity].contains($0.lockPolicy) }
        var safeguards = [
            "PRIMARY ACTION, clearly visible during this shot: \(motion).",
            "Animate the supplied still image as 2D hand-drawn cel animation. Preserve its specific line weight variation, palette, shadow shapes and level of detail without adding glossy highlights, gradients or decorative detail.",
            strictIdentity
                ? "Preserve the exact character identity, facial features, hairstyle, costume, colors, and body proportions from the reference image."
                : "Preserve the character design and proportions from the reference image.",
            "Maintain the original composition and a flat 2D illustration appearance; avoid 3D rendering, photorealism, new objects, and reframing."
        ]
        if !requestsTravel {
            safeguards.append("The character stays planted in exactly the same place. Keep both feet fixed. No walking, running, stepping, or body translation.")
        }
        if !shot.tracks.contains(where: { $0.target == .camera }) {
            safeguards.append("Keep the camera completely locked with no zoom, pan, tilt, or rotation.")
        }
        for layer in shot.layers where layer.isVisible && layer.kind == .character {
            guard let bibleID = layer.bibleID,
                  let character = project.characters.first(where: { $0.id == bibleID }) else { continue }
            let facts = ([character.description] + character.identityNotes + [character.appearance.hair, character.appearance.face, character.appearance.body] + character.appearance.accessories + character.costumes)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            safeguards.append("Character \(character.name), represented by layer \(layer.name): \(facts.joined(separator: "; ")). Keep this identity separate from every other character.")
            if let secondaryID = layer.secondaryBibleID,
               let secondary = project.characters.first(where: { $0.id == secondaryID }) {
                let secondaryFacts = ([secondary.description] + secondary.identityNotes + [secondary.appearance.hair, secondary.appearance.face, secondary.appearance.body] + secondary.appearance.accessories + secondary.costumes)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                safeguards.append("Second character \(secondary.name), also represented inside layer \(layer.name): \(secondaryFacts.joined(separator: "; ")). Keep \(secondary.name)'s face, hair, costume, body, and actions distinct from \(character.name) in every frame.")
            }
        }
        for layer in shot.layers where layer.isVisible && layer.kind == .background {
            guard let bibleID = layer.bibleID,
                  let location = project.locations.first(where: { $0.id == bibleID }) else { continue }
            let description = location.description.trimmingCharacters(in: .whitespacesAndNewlines)
            safeguards.append("Location \(location.name), represented by layer \(layer.name): \(description.isEmpty ? "preserve the supplied location design and layout" : description).")
        }
        let beats = shot.performanceBeats.sorted { $0.frame < $1.frame }.compactMap { beat -> String? in
            let instruction = beat.instruction.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !instruction.isEmpty else { return nil }
            let position = Int((Double(beat.frame) / Double(max(shot.frameCount - 1, 1)) * 100).rounded())
            let subject = beat.characterBibleID
                .flatMap { id in project.characters.first(where: { $0.id == id }) }
                .map { "Character \($0.name) alone" }
                ?? "the appropriate on-screen character"
            return "At about \(position)% of the shot, \(subject) performs this \(beat.kind.rawValue): \(instruction). Do not transfer this action to another character."
        }
        if beats.isEmpty {
            safeguards.append("Give the character subtle living performance: one natural blink near the middle, gentle breathing, and restrained hair and clothing follow-through. Keep these secondary motions small and do not change the primary action.")
        } else {
            safeguards.append("Performance timing: \(beats.joined(separator: " "))")
        }
        let contacts = shot.constraints.compactMap { constraint -> String? in
            guard let subject = shot.layers.first(where: { $0.id == constraint.subjectLayerID }),
                  let object = shot.layers.first(where: { $0.id == constraint.objectLayerID }) else { return nil }
            let denominator = Double(max(shot.frameCount - 1, 1))
            let start = Int((Double(constraint.startFrame) / denominator * 100).rounded())
            let end = Int((Double(constraint.endFrame) / denominator * 100).rounded())
            let continuity = constraint.maintainsContact ? "Maintain this contact continuously" : "Allow the contact to release naturally"
            return "From about \(start)% to \(end)%, keep \(subject.name)'s \(constraint.subjectAnchor) aligned with \(object.name)'s \(constraint.objectAnchor). \(continuity); preserve hand anatomy and prevent sliding, penetration, or object drift."
        }
        if !contacts.isEmpty { safeguards.append("Prompt-guided contact timing: \(contacts.joined(separator: " "))") }
        let styleNotes = project.style.dimensions.map(\.notes).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !styleNotes.isEmpty { safeguards.append("Project style: \(styleNotes.joined(separator: "; ")).") }
        if let profile = project.style.profile { safeguards.append(profile.promptFragment) }
        safeguards.append("Perform the PRIMARY ACTION exactly as directed: \(motion). Do not replace it with a different action.")
        safeguards.append("Every limb follows plausible anatomy. Keep hands, fingers, eyes, face, line work, colors, clothing details, and background stable without morphing, duplication, flicker, texture crawling, or frame-to-frame redesign.")
        safeguards.append("Silent visual shot without music, dialogue, or sound effects.")
        return safeguards.joined(separator: " ")
    }

    static func composedPrompt(for shot: Shot, style: StyleBible) -> String {
        composedPrompt(for: shot, project: RSSProject(name: "Prompt", style: style, shots: [shot]))
    }

    static func writeFittedPNG(_ data: Data, to output: URL, width: Int, height: Int) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw LTXRenderError.missingSource
        }
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let scale = min(Double(width) / Double(image.width), Double(height) / Double(image.height))
        let fitted = CGSize(width: Double(image.width) * scale, height: Double(image.height) * scale)
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (Double(width) - fitted.width) / 2, y: (Double(height) - fitted.height) / 2, width: fitted.width, height: fitted.height))
        guard let rendered = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(output as CFURL, "public.png" as CFString, 1, nil) else {
            throw LTXRenderError.missingOutput
        }
        CGImageDestinationAddImage(destination, rendered, nil)
        guard CGImageDestinationFinalize(destination) else { throw LTXRenderError.missingOutput }
    }

    private func execute(_ executable: URL, _ arguments: [String]) throws {
        var environment = ProcessInfo.processInfo.environment
        let toolDirectory = runtime.ffmpegURL.deletingLastPathComponent().path
        let currentPath = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        environment["PATH"] = "\(toolDirectory):\(currentPath)"
        let (status, message) = try ProcessExecution.run(executable, arguments: arguments, environment: environment)
        guard status == 0 else { throw LTXRenderError.processFailed(status, message) }
    }
}
