import CoreGraphics
import Foundation
import ImageIO

public struct VideoFinishRequest: Sendable {
    public var inputURL: URL
    public var outputURL: URL
    public var canvas: Canvas
    public var frameRate: Double
    public var progress: (@Sendable (RenderProgress) -> Void)?

    public init(inputURL: URL, outputURL: URL, canvas: Canvas, frameRate: Double, progress: (@Sendable (RenderProgress) -> Void)? = nil) {
        self.inputURL = inputURL
        self.outputURL = outputURL
        self.canvas = canvas
        self.frameRate = frameRate
        self.progress = progress
    }
}

public protocol VideoFinisher: Sendable {
    var id: String { get }
    var displayName: String { get }
    func finish(_ request: VideoFinishRequest) throws
}

public enum VideoFinishError: LocalizedError {
    case processFailed(String, Int32, String)
    case missingFrame
    case missingOutput

    public var errorDescription: String? {
        switch self {
        case .processFailed(let stage, let status, let message):
            "Final finishing failed during \(stage) (\(status)): \(message.split(separator: "\n").last.map(String.init) ?? "Unknown error")"
        case .missingFrame:
            "Final finishing could not read an extracted video frame."
        case .missingOutput:
            "Final finishing did not produce a movie."
        }
    }
}

public enum BackendSetupRunner {
    public static func run(scriptURL: URL) async throws {
        try await cancellableWorker {
            let (status, output) = try ProcessExecution.run(URL(filePath: "/bin/bash"), arguments: [scriptURL.path], timeout: 3_600)
            guard status == 0 else { throw VideoFinishError.processFailed("backend installation", status, output) }
        }
    }
}

public struct LanczosVideoFinisher: VideoFinisher {
    public let id = "builtin.lanczos"
    public let displayName = "Lanczos 1080p Output"
    public var ffmpegURL: URL

    public init(ffmpegURL: URL) { self.ffmpegURL = ffmpegURL }

    public func finish(_ request: VideoFinishRequest) throws {
        request.progress?(.init(0.15, "Scaling final frames"))
        try FileManager.default.createDirectory(at: request.outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let canvas = request.canvas
        let filter = "scale=\(canvas.width):\(canvas.height):force_original_aspect_ratio=decrease:flags=lanczos,pad=\(canvas.width):\(canvas.height):(ow-iw)/2:(oh-ih)/2:black,setsar=1"
        try run(ffmpegURL, ["-y", "-i", request.inputURL.path, "-vf", filter, "-c:v", "hevc_videotoolbox", "-tag:v", "hvc1", "-an", request.outputURL.path], stage: "encoding")
        guard FileManager.default.fileExists(atPath: request.outputURL.path) else { throw VideoFinishError.missingOutput }
        request.progress?(.init(1, "Final movie ready"))
    }
}

public struct RealESRGANMLXRuntime: Equatable, Sendable {
    public var executableURL: URL
    public var weightsURL: URL
    public var ffmpegURL: URL

    public init(executableURL: URL, weightsURL: URL, ffmpegURL: URL) {
        self.executableURL = executableURL
        self.weightsURL = weightsURL
        self.ffmpegURL = ffmpegURL
    }

    public var missingComponents: [String] {
        var missing: [String] = []
        if !FileManager.default.isExecutableFile(atPath: executableURL.path) { missing.append("MLX 실행 환경") }
        if !FileManager.default.fileExists(atPath: weightsURL.appending(path: "model.safetensors").path) { missing.append("애니 영상 복원 모델") }
        if !FileManager.default.isExecutableFile(atPath: ffmpegURL.path) { missing.append("ffmpeg") }
        return missing
    }

    public var isReady: Bool { missingComponents.isEmpty }

    public static func resolve(environment: [String: String] = ProcessInfo.processInfo.environment, applicationSupport: URL? = nil, developmentRoot: URL? = nil) -> Self {
        let support = applicationSupport ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let installedRoot = support.appending(path: "RSS Studio/Backends/RealESRGANMLX")
        let development = developmentRoot?.appending(path: "work/realesrgan-mlx")
        let installedExecutable = installedRoot.appending(path: ".venv/bin/realesrgan-mlx")
        let developmentExecutable = development?.appending(path: ".venv/bin/realesrgan-mlx")
        let executable = environment["RSS_REALESRGAN_MLX_EXECUTABLE"].map { URL(filePath: $0) }
            ?? (FileManager.default.isExecutableFile(atPath: installedExecutable.path) ? installedExecutable : developmentExecutable ?? installedExecutable)
        let weights = environment["RSS_REALESRGAN_MLX_WEIGHTS"].map { URL(filePath: $0) }
            ?? installedRoot.appending(path: "weights/Real-ESRGAN-animevideov3")
        let ffmpeg = environment["RSS_FFMPEG"].map { URL(filePath: $0) } ?? URL(filePath: "/opt/homebrew/bin/ffmpeg")
        return Self(executableURL: executable, weightsURL: weights, ffmpegURL: ffmpeg)
    }
}

public struct RealESRGANMLXVideoFinisher: VideoFinisher {
    public let id = "local.realesrgan-mlx.animevideo"
    public let displayName = "Real-ESRGAN MLX · Anime Video"
    public var runtime: RealESRGANMLXRuntime

    public init(runtime: RealESRGANMLXRuntime) { self.runtime = runtime }

    public func finish(_ request: VideoFinishRequest) throws {
        let fileManager = FileManager.default
        let job = request.outputURL.deletingLastPathComponent().appending(path: "finish-\(UUID())", directoryHint: .isDirectory)
        let inputFrames = job.appending(path: "input", directoryHint: .isDirectory)
        let restoredFrames = job.appending(path: "restored", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: inputFrames, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: restoredFrames, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: job) }

        request.progress?(.init(0.05, "Extracting final frames"))
        let inputPattern = inputFrames.appending(path: "frame-%06d.png")
        try run(runtime.ffmpegURL, ["-y", "-i", request.inputURL.path, "-fps_mode", "passthrough", "-start_number", "0", inputPattern.path], stage: "frame extraction")

        let firstFrame = inputFrames.appending(path: "frame-000000.png")
        guard let source = CGImageSourceCreateWithURL(firstFrame as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double else {
            throw VideoFinishError.missingFrame
        }
        let targetScale = max(1, min(Double(request.canvas.width) / width, Double(request.canvas.height) / height))

        request.progress?(.init(0.12, "Restoring anime line art with MLX"))
        try run(runtime.executableURL, [
            "-i", inputFrames.path,
            "-o", restoredFrames.path,
            "-n", "realesr-animevideov3",
            "-s", String(targetScale),
            "-t", "256",
            "--weights_dir", runtime.weightsURL.path
        ], stage: "MLX restoration")

        request.progress?(.init(0.88, "Encoding restored final movie"))
        let restoredPattern = restoredFrames.appending(path: "frame-%06d_realesr-animevideov3.png")
        let canvas = request.canvas
        let filter = "scale=\(canvas.width):\(canvas.height):force_original_aspect_ratio=decrease:flags=lanczos,pad=\(canvas.width):\(canvas.height):(ow-iw)/2:(oh-ih)/2:black,setsar=1"
        try run(runtime.ffmpegURL, ["-y", "-framerate", String(request.frameRate), "-start_number", "0", "-i", restoredPattern.path, "-vf", filter, "-c:v", "hevc_videotoolbox", "-tag:v", "hvc1", "-an", request.outputURL.path], stage: "final encoding")
        guard fileManager.fileExists(atPath: request.outputURL.path) else { throw VideoFinishError.missingOutput }
        request.progress?(.init(1, "Restored final movie ready"))
    }
}

private func run(_ executable: URL, _ arguments: [String], stage: String) throws {
    var environment = ProcessInfo.processInfo.environment
    let currentPath = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
    environment["PATH"] = "\(executable.deletingLastPathComponent().path):\(currentPath)"
    let (status, message) = try ProcessExecution.run(executable, arguments: arguments, environment: environment)
    guard status == 0 else { throw VideoFinishError.processFailed(stage, status, message) }
}
