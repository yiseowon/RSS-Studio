import Foundation

public struct SAM21Runtime: Equatable, Sendable {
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

    public var missingComponents: [String] {
        var missing: [String] = []
        let files = FileManager.default
        if !files.isExecutableFile(atPath: pythonURL.path) { missing.append("Python + MLX environment") }
        if !files.fileExists(atPath: workerURL.path) { missing.append("SAM worker") }
        if !files.fileExists(atPath: sourceRoot.path) { missing.append("SAM source") }
        if !files.fileExists(atPath: weightsURL.path) { missing.append("SAM 2.1 Small weights") }
        return missing
    }

    public var isReady: Bool { missingComponents.isEmpty }

    public func processor() throws -> SAM21MLXProcessor {
        let missing = missingComponents
        guard missing.isEmpty else { throw BackendRuntimeError.incomplete("SAM 2.1 MLX", missing) }
        return SAM21MLXProcessor(pythonURL: pythonURL, workerURL: workerURL, sourceRoot: sourceRoot, weightsURL: weightsURL)
    }

    public static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        applicationSupport: URL? = nil,
        developmentRoot: URL? = nil
    ) -> SAM21Runtime {
        let support = applicationSupport ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let installedRoot = support.appending(path: "RSS Studio/Backends/SAM21MLX", directoryHint: .isDirectory)
        let installed = runtime(root: installedRoot, sourceRoot: installedRoot.appending(path: "sam2.1_mlx/src"), environment: environment)
        if installed.isReady || developmentRoot == nil { return installed }

        let root = developmentRoot!
        return runtime(
            root: root,
            sourceRoot: root.appending(path: "work/vendor/sam2.1_mlx/src"),
            weightsRoot: root.appending(path: "work/vendor/sam2.1_mlx/weights"),
            workerURL: root.appending(path: "Backends/SAM21MLX/worker.py"),
            environment: environment
        )
    }

    private static func runtime(
        root: URL,
        sourceRoot: URL,
        weightsRoot: URL? = nil,
        workerURL: URL? = nil,
        environment: [String: String]
    ) -> SAM21Runtime {
        func overridden(_ key: String, _ fallback: URL) -> URL {
            environment[key].map { URL(filePath: $0) } ?? fallback
        }
        return SAM21Runtime(
            pythonURL: overridden("RSS_SAM21_PYTHON", root.appending(path: ".venv/bin/python")),
            workerURL: overridden("RSS_SAM21_WORKER", workerURL ?? root.appending(path: "worker.py")),
            sourceRoot: overridden("RSS_SAM21_SOURCE", sourceRoot),
            weightsURL: overridden("RSS_SAM21_WEIGHTS", (weightsRoot ?? root.appending(path: "weights")).appending(path: "sam2.1_hiera_small.safetensors"))
        )
    }
}

public enum BackendRuntimeError: LocalizedError {
    case incomplete(String, [String])

    public var errorDescription: String? {
        switch self {
        case .incomplete(let name, let missing): "\(name) is not ready. Missing: \(missing.joined(separator: ", "))."
        }
    }
}

public struct DepthAnythingRuntime: Equatable, Sendable {
    public var modelURL: URL

    public init(modelURL: URL) { self.modelURL = modelURL }

    public var isReady: Bool { FileManager.default.fileExists(atPath: modelURL.path) }

    public func processor() throws -> DepthAnythingCoreMLProcessor {
        guard isReady else { throw BackendRuntimeError.incomplete("Depth Anything V2 Core ML", ["model package"]) }
        return DepthAnythingCoreMLProcessor(modelURL: modelURL)
    }

    public static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        applicationSupport: URL? = nil,
        developmentRoot: URL? = nil
    ) -> DepthAnythingRuntime {
        if let path = environment["RSS_DEPTH_ANYTHING_MODEL"] {
            return DepthAnythingRuntime(modelURL: URL(filePath: path))
        }
        let support = applicationSupport ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let installed = support.appending(path: "RSS Studio/Backends/DepthAnythingV2/DepthAnythingV2SmallF16.mlpackage")
        if FileManager.default.fileExists(atPath: installed.path) || developmentRoot == nil {
            return DepthAnythingRuntime(modelURL: installed)
        }
        return DepthAnythingRuntime(modelURL: developmentRoot!.appending(path: "work/models/depth-anything-v2-small/DepthAnythingV2SmallF16.mlpackage"))
    }
}
