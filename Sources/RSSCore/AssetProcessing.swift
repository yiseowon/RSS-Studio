import Foundation

public enum MaskPointLabel: String, Codable, Sendable { case foreground, background }

public struct MaskPoint: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var x: Double
    public var y: Double
    public var label: MaskPointLabel

    public init(id: UUID = UUID(), x: Double, y: Double, label: MaskPointLabel) {
        self.id = id
        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
        self.label = label
    }
}

public struct AssetProcessRequest: Sendable {
    public var source: AssetReference
    public var sourceData: Data
    public var points: [MaskPoint]
    public var outputDirectory: URL

    public init(source: AssetReference, sourceData: Data, points: [MaskPoint], outputDirectory: URL) {
        self.source = source
        self.sourceData = sourceData
        self.points = points
        self.outputDirectory = outputDirectory
    }
}

public struct AssetProcessResult: Sendable {
    public var processorID: String
    public var maskData: Data
    public var cutoutData: Data
}

public protocol AssetProcessor: Sendable {
    var id: String { get }
    var displayName: String { get }
    func process(_ request: AssetProcessRequest) async throws -> AssetProcessResult
}

public struct DepthProcessRequest: Sendable {
    public var source: AssetReference
    public var sourceData: Data
    public var outputDirectory: URL

    public init(source: AssetReference, sourceData: Data, outputDirectory: URL) {
        self.source = source
        self.sourceData = sourceData
        self.outputDirectory = outputDirectory
    }
}

public struct DepthProcessResult: Sendable {
    public var processorID: String
    public var depthMapData: Data

    public init(processorID: String, depthMapData: Data) {
        self.processorID = processorID
        self.depthMapData = depthMapData
    }
}

public protocol DepthProcessor: Sendable {
    var id: String { get }
    var displayName: String { get }
    func processDepth(_ request: DepthProcessRequest) async throws -> DepthProcessResult
}

public enum AssetProcessingError: LocalizedError {
    case noPromptPoints
    case executableNotFound(String)
    case processFailed(Int32, String)
    case missingResult

    public var errorDescription: String? {
        switch self {
        case .noPromptPoints: "Add at least one foreground or background point."
        case .executableNotFound(let path): "Asset processor executable not found: \(path)"
        case .processFailed(let status, let message): "Asset processor exited with status \(status): \(message)"
        case .missingResult: "Asset processor did not produce a mask and cutout."
        }
    }
}

public struct SAM21MLXProcessor: AssetProcessor {
    public let id = "local.sam21-mlx"
    public let displayName = "SAM 2.1 MLX"
    public var pythonURL: URL
    public var workerURL: URL
    public var sourceRoot: URL
    public var weightsURL: URL

    public init(pythonURL: URL, workerURL: URL, sourceRoot: URL, weightsURL: URL) {
        self.pythonURL = pythonURL
        self.workerURL = workerURL
        self.sourceRoot = sourceRoot
        self.weightsURL = weightsURL
    }

    public func process(_ request: AssetProcessRequest) async throws -> AssetProcessResult {
        guard !request.points.isEmpty else { throw AssetProcessingError.noPromptPoints }
        return try await Task.detached(priority: .userInitiated) { try run(request) }.value
    }

    private func run(_ request: AssetProcessRequest) throws -> AssetProcessResult {
        guard FileManager.default.isExecutableFile(atPath: pythonURL.path) else {
            throw AssetProcessingError.executableNotFound(pythonURL.path)
        }
        try FileManager.default.createDirectory(at: request.outputDirectory, withIntermediateDirectories: true)
        let input = request.outputDirectory.appending(path: "input.png")
        let mask = request.outputDirectory.appending(path: "mask.png")
        let cutout = request.outputDirectory.appending(path: "cutout.png")
        try request.sourceData.write(to: input, options: .atomic)
        let points = String(decoding: try JSONEncoder().encode(request.points), as: UTF8.self)
        let process = Process()
        let errors = Pipe()
        process.executableURL = pythonURL
        process.standardError = errors
        process.arguments = [workerURL.path, "--source-root", sourceRoot.path, "--weights", weightsURL.path, "--image", input.path, "--points", points, "--mask", mask.path, "--cutout", cutout.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw AssetProcessingError.processFailed(process.terminationStatus, String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
        }
        guard let maskData = try? Data(contentsOf: mask), let cutoutData = try? Data(contentsOf: cutout) else {
            throw AssetProcessingError.missingResult
        }
        return AssetProcessResult(processorID: id, maskData: maskData, cutoutData: cutoutData)
    }
}
