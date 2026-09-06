import Foundation

public struct RendererPluginManifest: Codable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var executable: String
    public var arguments: [String]
    public var outputFile: String
    public var capabilities: Set<RendererCapability>
    public var qualities: Set<RenderQuality>

    public init(id: String, displayName: String, executable: String, arguments: [String], outputFile: String, capabilities: Set<RendererCapability>, qualities: Set<RenderQuality> = [.preview, .final]) {
        self.id = id
        self.displayName = displayName
        self.executable = executable
        self.arguments = arguments
        self.outputFile = outputFile
        self.capabilities = capabilities
        self.qualities = qualities
    }

    public static func load(from directory: URL) throws -> [(manifest: Self, directory: URL)] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { (try JSONDecoder.rss.decode(Self.self, from: Data(contentsOf: $0)), $0.deletingLastPathComponent()) }
    }
}

public enum ExternalRendererError: LocalizedError {
    case executableNotFound(String)
    case invalidOutputPath(String)
    case processFailed(Int32, String)
    case missingOutput(String)

    public var errorDescription: String? {
        switch self {
        case .executableNotFound(let path): "Renderer executable not found: \(path)"
        case .invalidOutputPath(let path): "Renderer output must stay inside its output directory: \(path)"
        case .processFailed(let status, let message): "Renderer exited with status \(status): \(message)"
        case .missingOutput(let path): "Renderer did not create its declared output: \(path)"
        }
    }
}

public struct ExternalProcessRenderer: ShotRenderer {
    public var id: String { manifest.id }
    public var displayName: String { manifest.displayName }
    public var capabilities: Set<RendererCapability> { manifest.capabilities }

    private let manifest: RendererPluginManifest
    private let pluginDirectory: URL

    public init(manifest: RendererPluginManifest, pluginDirectory: URL) {
        self.manifest = manifest
        self.pluginDirectory = pluginDirectory
    }

    public func canRender(_ request: RenderRequest) async -> Bool {
        manifest.qualities.contains(request.quality) && FileManager.default.isExecutableFile(atPath: executableURL.path)
    }

    public func render(_ request: RenderRequest) async throws -> RenderResult {
        try await Task.detached(priority: request.quality == .preview ? .userInitiated : .utility) {
            try run(request)
        }.value
    }

    private var executableURL: URL {
        manifest.executable.hasPrefix("/") ? URL(filePath: manifest.executable) : pluginDirectory.appending(path: manifest.executable)
    }

    private func run(_ request: RenderRequest) throws -> RenderResult {
        let clock = ContinuousClock()
        let started = clock.now
        guard FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw ExternalRendererError.executableNotFound(executableURL.path)
        }
        let runDirectory = request.outputDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let packageURL = runDirectory.appending(path: "request.rssproject", directoryHint: .isDirectory)
        let planURL = runDirectory.appending(path: "render-plan.json")
        try FileManager.default.createDirectory(at: runDirectory, withIntermediateDirectories: true)
        try ProjectArchive(project: request.project, assets: request.assets).fileWrapper().write(to: packageURL, options: .atomic, originalContentsURL: nil)
        try JSONEncoder.rss.encode(RenderPlanCompiler().compile(request)).write(to: planURL, options: .atomic)

        let outputURL = runDirectory.appending(path: manifest.outputFile).standardizedFileURL
        guard outputURL.path.hasPrefix(runDirectory.standardizedFileURL.path + "/") else {
            throw ExternalRendererError.invalidOutputPath(manifest.outputFile)
        }
        let process = Process()
        let errors = Pipe()
        process.executableURL = executableURL
        process.currentDirectoryURL = pluginDirectory
        process.standardError = errors
        process.arguments = manifest.arguments.map {
            $0.replacingOccurrences(of: "{request}", with: packageURL.path)
                .replacingOccurrences(of: "{plan}", with: planURL.path)
                .replacingOccurrences(of: "{output}", with: runDirectory.path)
        }
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw ExternalRendererError.processFailed(process.terminationStatus, message)
        }
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw ExternalRendererError.missingOutput(outputURL.path)
        }
        return RenderResult(rendererID: id, outputURL: outputURL, elapsed: started.duration(to: clock.now))
    }
}
