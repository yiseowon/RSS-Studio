import Foundation
import CoreGraphics
import CoreImage
import ImageIO

public struct ImageEditRequest: Sendable {
    public var sourceData: Data
    public var referenceData: [Data]
    public var maskData: Data?
    public var prompt: String
    public var negativePrompt: String?
    public var width: Int
    public var height: Int
    public var steps: Int
    public var guidance: Double
    public var seed: Int
    public var outputDirectory: URL
    public var progress: (@Sendable (RenderProgress) -> Void)?

    public init(sourceData: Data, referenceData: [Data] = [], maskData: Data? = nil, prompt: String, negativePrompt: String? = nil, width: Int, height: Int, steps: Int = 20, guidance: Double = 4, seed: Int = 0, outputDirectory: URL, progress: (@Sendable (RenderProgress) -> Void)? = nil) {
        self.sourceData = sourceData
        self.referenceData = referenceData
        self.maskData = maskData
        self.prompt = prompt
        self.negativePrompt = negativePrompt
        self.width = width
        self.height = height
        self.steps = steps
        self.guidance = guidance
        self.seed = seed
        self.outputDirectory = outputDirectory
        self.progress = progress
    }
}

public struct ImageEditResult: Sendable {
    public var processorID: String
    public var imageData: Data
}

public protocol ImageEditProcessor: Sendable {
    var id: String { get }
    func edit(_ request: ImageEditRequest) async throws -> ImageEditResult
}

public enum ImageEditError: LocalizedError {
    case emptyPrompt
    case executableNotFound(String)
    case processFailed(Int32, String)
    case missingResult

    public var errorDescription: String? {
        switch self {
        case .emptyPrompt: "Enter an edit instruction."
        case .executableNotFound(let path): "MLX-Gen executable not found: \(path)"
        case .processFailed(let status, let message): "Qwen Image Edit exited with status \(status): \(message)"
        case .missingResult: "Qwen Image Edit did not produce an image."
        }
    }
}

public struct QwenImageEditMLXProcessor: ImageEditProcessor {
    public let id = "local.qwen-image-edit-2511-mlx"
    public var executableURL: URL
    public var model: String

    public init(executableURL: URL, model: String = "AbstractFramework/qwen-image-edit-2511-4bit") {
        self.executableURL = executableURL
        self.model = model
    }

    public func edit(_ request: ImageEditRequest) async throws -> ImageEditResult {
        guard !request.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ImageEditError.emptyPrompt }
        return try await cancellableWorker { try run(request) }
    }

    private func run(_ request: ImageEditRequest) throws -> ImageEditResult {
        if request.maskData != nil {
            guard request.referenceData.isEmpty,
                  let decoded = CGImageSourceCreateWithData(request.sourceData as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(decoded, 0, nil),
                  image.width == request.width, image.height == request.height else {
                throw ImageEditError.processFailed(0, "Masked edits require the original image dimensions and no additional reference images. Compose the scene without a mask first.")
            }
        }
        request.progress?(.init(0.03, "Preparing source and references"))
        guard FileManager.default.isExecutableFile(atPath: executableURL.path) else { throw ImageEditError.executableNotFound(executableURL.path) }
        try FileManager.default.createDirectory(at: request.outputDirectory, withIntermediateDirectories: true)
        let input = request.outputDirectory.appending(path: "input.png")
        let mask = request.outputDirectory.appending(path: "mask.png")
        let output = request.outputDirectory.appending(path: "edited.png")
        let preparedSource = Self.preparedCanvas(from: request.sourceData, width: request.width, height: request.height) ?? request.sourceData
        try preparedSource.write(to: input, options: .atomic)
        if let maskData = request.maskData { try maskData.write(to: mask, options: .atomic) }

        var arguments = ["generate", "--model", model, "--task", "edit", "--image", input.path, "--prompt", request.prompt, "--width", "\(request.width)", "--height", "\(request.height)", "--steps", "\(request.steps)", "--guidance", "\(request.guidance)", "--seed", "\(request.seed)", "--low-ram", "--no-progress", "--output", output.path]
        if let negative = request.negativePrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !negative.isEmpty {
            arguments += ["--negative", negative]
        }
        for (index, data) in request.referenceData.enumerated() {
            let reference = request.outputDirectory.appending(path: "reference-\(index + 1).png")
            try data.write(to: reference, options: .atomic)
            arguments += ["--image", reference.path]
        }
        arguments += ["--canvas-policy", "exact-resize"]
        if request.maskData != nil { arguments += ["--mask-path", mask.path] }
        request.progress?(.init(0.12, "Generating image with Qwen"))
        let (status, message) = try ProcessExecution.run(executableURL, arguments: arguments)
        guard status == 0 else { throw ImageEditError.processFailed(status, message) }
        request.progress?(.init(0.94, "Loading generated image"))
        guard let data = try? Data(contentsOf: output),
              let decoded = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(decoded, 0, nil) else { throw ImageEditError.missingResult }
        guard image.width == request.width, image.height == request.height else {
            throw ImageEditError.processFailed(0, "Generated image is \(image.width)×\(image.height); expected \(request.width)×\(request.height). The backend did not honor the Shot canvas.")
        }
        return ImageEditResult(processorID: id, imageData: data)
    }

    private static func preparedCanvas(from data: Data, width: Int, height: Int) -> Data? {
        guard width > 0, height > 0,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }

        let target = CGRect(x: 0, y: 0, width: width, height: height)
        let fillScale = max(Double(width) / Double(image.width), Double(height) / Double(image.height))
        let fillSize = CGSize(width: Double(image.width) * fillScale, height: Double(image.height) * fillScale)
        let fillRect = CGRect(x: (Double(width) - fillSize.width) / 2, y: (Double(height) - fillSize.height) / 2, width: fillSize.width, height: fillSize.height)
        let ciContext = CIContext(options: [.useSoftwareRenderer: false])
        let background = CIImage(cgImage: image)
            .transformed(by: CGAffineTransform(translationX: fillRect.minX, y: fillRect.minY).scaledBy(x: fillScale, y: fillScale))
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 28])
            .cropped(to: target)
        if let blurred = ciContext.createCGImage(background, from: target) {
            context.draw(blurred, in: target)
        }

        let fitScale = min(Double(width) / Double(image.width), Double(height) / Double(image.height))
        let fitSize = CGSize(width: Double(image.width) * fitScale, height: Double(image.height) * fitScale)
        context.draw(image, in: CGRect(x: (Double(width) - fitSize.width) / 2, y: (Double(height) - fitSize.height) / 2, width: fitSize.width, height: fitSize.height))
        guard let canvas = context.makeImage() else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, canvas, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}

public struct QwenImageEditRuntime: Equatable, Sendable {
    public static let model = "AbstractFramework/qwen-image-edit-2511-4bit"
    public static let highFidelityModel = "AbstractFramework/qwen-image-edit-2511-8bit"
    public var executableURL: URL
    public var cacheURL: URL
    public var modelID: String

    public init(executableURL: URL, cacheURL: URL, model: String = Self.model) {
        self.executableURL = executableURL
        self.cacheURL = cacheURL
        self.modelID = model
    }

    public var isRuntimeReady: Bool { FileManager.default.isExecutableFile(atPath: executableURL.path) }
    public var isModelReady: Bool {
        let repository = cacheURL.appending(path: "models--\(modelID.replacingOccurrences(of: "/", with: "--"))")
        let snapshots = repository.appending(path: "snapshots")
        if let files = FileManager.default.enumerator(at: repository, includingPropertiesForKeys: nil),
           files.compactMap({ $0 as? URL }).contains(where: { $0.pathExtension == "incomplete" }) { return false }
        guard let folders = try? FileManager.default.contentsOfDirectory(at: snapshots, includingPropertiesForKeys: nil) else { return false }
        return folders.contains { snapshot in
            if FileManager.default.fileExists(atPath: snapshot.appending(path: "model_index.json").path) { return true }
            let requiredComponentIndexes = [
                "text_encoder/model.safetensors.index.json",
                "transformer/model.safetensors.index.json",
                "vae/model.safetensors.index.json",
                "tokenizer/tokenizer.json"
            ]
            return requiredComponentIndexes.allSatisfy {
                FileManager.default.fileExists(atPath: snapshot.appending(path: $0).path)
            }
        }
    }
    public var isReady: Bool { isRuntimeReady && isModelReady }

    public func processor() throws -> QwenImageEditMLXProcessor {
        var missing: [String] = []
        if !isRuntimeReady { missing.append("MLX-Gen runtime") }
        if !isModelReady {
            let precision = modelID == Self.highFidelityModel ? "8-bit" : "4-bit"
            missing.append("Qwen Image Edit 2511 \(precision) model")
        }
        guard missing.isEmpty else { throw BackendRuntimeError.incomplete("Qwen Image Edit 2511 MLX", missing) }
        return QwenImageEditMLXProcessor(executableURL: executableURL, model: modelID)
    }

    public static func resolve(model: String = Self.model, environment: [String: String] = ProcessInfo.processInfo.environment, developmentRoot: URL? = nil) -> Self {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let installedExecutable = home.appending(path: ".local/bin/mlxgen")
        let developmentExecutable = developmentRoot?.appending(path: ".venv/bin/mlxgen")
        let fallbackExecutable = FileManager.default.isExecutableFile(atPath: installedExecutable.path)
            ? installedExecutable
            : developmentExecutable.flatMap {
                FileManager.default.isExecutableFile(atPath: $0.path) ? $0 : nil
            } ?? installedExecutable
        let executable = environment["RSS_QWEN_EDIT_EXECUTABLE"].map { URL(filePath: $0) }
            ?? fallbackExecutable
        let cache = environment["HF_HOME"].map { URL(filePath: $0).appending(path: "hub") }
            ?? home.appending(path: ".cache/huggingface/hub")
        return Self(executableURL: executable, cacheURL: cache, model: model)
    }
}
