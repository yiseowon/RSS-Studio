import Foundation

public struct AnimeStyleDatasetReport: Equatable, Sendable {
    public let imageCount: Int
    public let pairedCount: Int
    public let missingCaptions: [String]
    public let orphanedCaptions: [String]

    public var isSmokeReady: Bool { pairedCount >= 12 && missingCaptions.isEmpty }
    public var isPilotReady: Bool { pairedCount >= 200 && missingCaptions.isEmpty }

    public static func inspect(_ directory: URL, files: FileManager = .default) throws -> Self {
        let contents = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let imageExtensions = Set(["png", "jpg", "jpeg", "webp"])
        let images = contents.filter { imageExtensions.contains($0.pathExtension.lowercased()) }
        let captions = contents.filter { $0.pathExtension.lowercased() == "txt" }
        let imageNames = Set(images.map { $0.deletingPathExtension().lastPathComponent })
        let captionNames = Set(captions.map { $0.deletingPathExtension().lastPathComponent })
        return Self(
            imageCount: images.count,
            pairedCount: imageNames.intersection(captionNames).count,
            missingCaptions: imageNames.subtracting(captionNames).sorted(),
            orphanedCaptions: captionNames.subtracting(imageNames).sorted()
        )
    }
}

public struct AnimeStyleTrainingRuntime: Equatable, Sendable {
    public let executableURL: URL
    public let modelCacheURL: URL

    public var isTrainerReady: Bool { FileManager.default.isExecutableFile(atPath: executableURL.path) }
    public var isModelReady: Bool { FileManager.default.fileExists(atPath: modelCacheURL.path) }
    public var isReady: Bool { isTrainerReady && isModelReady }

    public static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        developmentRoot: URL? = nil
    ) -> Self {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return Self(
            executableURL: environment["RSS_ANIME_TRAINER"].map { URL(filePath: $0) }
                ?? developmentRoot?.appending(path: ".venv/bin/mflux-train")
                ?? home.appending(path: "Library/Application Support/RSS Studio/Backends/AnimeCore/.venv/bin/mflux-train"),
            modelCacheURL: environment["RSS_ANIME_MODEL_CACHE"].map { URL(filePath: $0) }
                ?? home.appending(path: ".cache/huggingface/hub/models--black-forest-labs--FLUX.2-klein-base-4B")
        )
    }
}

public struct AnimeStyleTrainer: Sendable {
    public let runtime: AnimeStyleTrainingRuntime

    public init(runtime: AnimeStyleTrainingRuntime) { self.runtime = runtime }

    public func train(dataset: URL, output: URL) async throws -> URL {
        guard runtime.isReady else {
            var missing: [String] = []
            if !runtime.isTrainerReady { missing.append("MFLUX 학습기") }
            if !runtime.isModelReady { missing.append("FLUX.2 Klein Base 4B") }
            throw BackendRuntimeError.incomplete("RSS Anime Core", missing)
        }
        let report = try AnimeStyleDatasetReport.inspect(dataset)
        guard report.isSmokeReady else {
            throw BackendRuntimeError.incomplete("학습 데이터", ["캡션이 짝지어진 이미지 12장 이상"])
        }
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let configURL = output.appending(path: "training.json")
        let targets: [[String: Any]] = [
            ["module_path": "transformer_blocks.{block}.attn.to_q", "blocks": ["start": 0, "end": 5], "rank": 8],
            ["module_path": "transformer_blocks.{block}.attn.to_k", "blocks": ["start": 0, "end": 5], "rank": 8],
            ["module_path": "transformer_blocks.{block}.attn.to_v", "blocks": ["start": 0, "end": 5], "rank": 8],
            ["module_path": "transformer_blocks.{block}.attn.to_out", "blocks": ["start": 0, "end": 5], "rank": 8],
            ["module_path": "single_transformer_blocks.{block}.attn.to_qkv_mlp_proj", "blocks": ["start": 0, "end": 20], "rank": 8],
            ["module_path": "single_transformer_blocks.{block}.attn.to_out", "blocks": ["start": 0, "end": 20], "rank": 8]
        ]
        let config: [String: Any] = [
            "model": "flux2-klein-base-4b", "data": dataset.path, "seed": 20260910,
            "steps": 40, "guidance": 1.0, "low_ram": true, "max_resolution": 512,
            "training_loop": ["num_epochs": 10, "batch_size": 1, "timestep_low": 25, "timestep_high": 40],
            "optimizer": ["name": "AdamW", "learning_rate": 0.0001],
            "checkpoint": ["output_path": output.path, "save_frequency": 60],
            "monitoring": [
                "preview_width": 512, "preview_height": 288,
                "plot_frequency": 12, "generate_image_frequency": 60
            ],
            "lora_layers": ["targets": targets]
        ]
        try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]).write(to: configURL, options: .atomic)
        let (status, log) = try await cancellableWorker {
            try ProcessExecution.run(self.runtime.executableURL, arguments: ["--config", configURL.path, "--json-events"], timeout: 7_200)
        }
        try log.write(to: output.appending(path: "training.log"), atomically: true, encoding: .utf8)
        guard status == 0 else { throw BackendRuntimeError.incomplete("RSS Anime Core 학습", [log]) }
        return output
    }
}
