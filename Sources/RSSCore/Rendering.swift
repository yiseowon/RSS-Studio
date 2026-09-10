import Foundation

public enum RenderQuality: String, Codable, Sendable { case preview, final }

public struct RenderProgress: Sendable {
    public var fraction: Double
    public var stage: String
    public init(_ fraction: Double, _ stage: String) {
        self.fraction = min(max(fraction, 0), 1)
        self.stage = stage
    }
}

public enum LayerRenderMode: String, Codable, Sendable {
    case restoreOriginalPixels
    case reuseApprovedLayer
    case regenerateWithStructure
    case regenerateWithIdentity
    case regenerateWithStyle
    case regenerateFreely
}

public struct LayerRenderInstruction: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID { layerID }
    public var layerID: UUID
    public var layerName: String
    public var kind: LayerKind
    public var lockPolicy: LockPolicy
    public var opacity: Double
    public var mode: LayerRenderMode
    public var source: AssetReference?
    public var mask: AssetReference?
    public var depth: AssetReference?
    public var bibleID: UUID?
    public var secondaryBibleID: UUID?

    public var layer: Layer {
        Layer(id: layerID, name: layerName, kind: kind, source: source, lockPolicy: lockPolicy, opacity: opacity, mask: mask, depth: depth, bibleID: bibleID, secondaryBibleID: secondaryBibleID)
    }
}

public struct RenderPlan: Codable, Hashable, Sendable {
    public var projectID: UUID
    public var shotID: UUID
    public var quality: RenderQuality
    public var canvas: Canvas
    public var frameRate: FrameRate
    public var frameCount: Int
    public var layers: [LayerRenderInstruction]
    public var tracks: [Track]
    public var xSheet: XSheet
    public var constraints: [InteractionConstraint]
    public var audioClips: [AudioClip]
    public var dialogueCues: [DialogueCue]
    public var motionPrompt: String?
    public var motionSeed: Int?
    public var motionQuality: VideoGenerationQuality?
    public var performanceBeats: [PerformanceBeat]?
    public var characters: [CharacterBible]
    public var locations: [LocationBible]
    public var style: StyleBible
}

public struct RenderPlanCompiler: Sendable {
    public init() {}

    public func compile(_ request: RenderRequest) throws -> RenderPlan {
        guard let shot = request.project.shots.first(where: { $0.id == request.shotID }) else {
            throw RenderError.shotNotFound(request.shotID)
        }
        let visibleLayers = shot.layers.filter(\.isVisible)
        let instructions = visibleLayers.map { layer in
            let bibleID = resolvedBibleID(for: layer, in: request.project)
            return LayerRenderInstruction(layerID: layer.id, layerName: layer.name, kind: layer.kind, lockPolicy: layer.lockPolicy, opacity: layer.opacity, mode: mode(for: layer.lockPolicy), source: layer.source, mask: layer.mask, depth: layer.depth, bibleID: bibleID, secondaryBibleID: layer.secondaryBibleID)
        }
        let characterIDs = Set(instructions.filter { $0.kind == .character }.compactMap(\.bibleID))
            .union(instructions.filter { $0.kind == .character }.compactMap(\.secondaryBibleID))
            .union(shot.dialogueCues.compactMap(\.characterID))
        let hasUnboundCharacter = instructions.contains { $0.kind == .character && $0.bibleID == nil }
        let locationIDs = Set(instructions.filter { $0.kind == .background }.compactMap(\.bibleID))
        let hasUnboundLocation = instructions.contains { $0.kind == .background && $0.bibleID == nil }
        return RenderPlan(
            projectID: request.project.id,
            shotID: shot.id,
            quality: request.quality,
            canvas: request.project.canvas,
            frameRate: request.project.frameRate,
            frameCount: shot.frameCount,
            layers: instructions,
            tracks: shot.tracks,
            xSheet: shot.xSheet,
            constraints: shot.constraints,
            audioClips: shot.audioClips,
            dialogueCues: shot.dialogueCues,
            motionPrompt: shot.motionPrompt,
            motionSeed: shot.motionSeed,
            motionQuality: shot.motionQuality,
            performanceBeats: shot.performanceBeats,
            characters: hasUnboundCharacter ? request.project.characters : request.project.characters.filter { characterIDs.contains($0.id) },
            locations: hasUnboundLocation ? request.project.locations : request.project.locations.filter { locationIDs.contains($0.id) },
            style: request.project.style
        )
    }

    private func resolvedBibleID(for layer: Layer, in project: RSSProject) -> UUID? {
        if let bibleID = layer.bibleID { return bibleID }
        switch layer.kind {
        case .character:
            let matches = project.characters.filter { $0.name.caseInsensitiveCompare(layer.name) == .orderedSame }
            return matches.count == 1 ? matches[0].id : nil
        case .background:
            let matches = project.locations.filter { $0.name.caseInsensitiveCompare(layer.name) == .orderedSame }
            return matches.count == 1 ? matches[0].id : nil
        case .prop, .effect, .adjustment:
            return nil
        }
    }

    private func mode(for policy: LockPolicy) -> LayerRenderMode {
        switch policy {
        case .hardPixel: .restoreOriginalPixels
        case .layer: .reuseApprovedLayer
        case .structure: .regenerateWithStructure
        case .identity: .regenerateWithIdentity
        case .style: .regenerateWithStyle
        case .free: .regenerateFreely
        }
    }
}

public struct RenderRequest: Sendable {
    public var project: RSSProject
    public var shotID: UUID
    public var quality: RenderQuality
    public var outputDirectory: URL
    public var assets: [String: Data]
    public var endingFrameData: Data?
    public var progress: (@Sendable (RenderProgress) -> Void)?

    public init(project: RSSProject, shotID: UUID, quality: RenderQuality, outputDirectory: URL, assets: [String: Data] = [:], progress: (@Sendable (RenderProgress) -> Void)? = nil) {
        self.project = project
        self.shotID = shotID
        self.quality = quality
        self.outputDirectory = outputDirectory
        self.assets = assets
        self.progress = progress
    }

    public init(plan: RenderPlan, rendererID: String? = nil, outputDirectory: URL, assets: [String: Data] = [:]) {
        let shot = Shot(
            id: plan.shotID,
            name: "Retake",
            frameCount: plan.frameCount,
            layers: plan.layers.map(\.layer),
            tracks: plan.tracks,
            xSheet: plan.xSheet,
            constraints: plan.constraints,
            audioClips: plan.audioClips,
            dialogueCues: plan.dialogueCues,
            motionPrompt: plan.motionPrompt ?? "",
            motionSeed: plan.motionSeed ?? 0,
            motionQuality: plan.motionQuality ?? .balanced,
            performanceBeats: plan.performanceBeats ?? [],
            preferredRendererID: rendererID
        )
        var project = RSSProject(
            id: plan.projectID,
            name: "Retake",
            canvas: plan.canvas,
            frameRate: plan.frameRate,
            characters: plan.characters,
            locations: plan.locations,
            style: plan.style,
            shots: [shot]
        )
        project.schemaVersion = RSSProject.currentSchemaVersion
        self.init(project: project, shotID: plan.shotID, quality: plan.quality, outputDirectory: outputDirectory, assets: assets)
    }

    public func data(for reference: AssetReference) -> Data? {
        assets[URL(filePath: reference.relativePath).lastPathComponent]
    }
}

public struct RenderResult: Sendable {
    public var rendererID: String
    public var outputURL: URL
    public var elapsed: Duration
    public var finisherID: String?

    public init(rendererID: String, outputURL: URL, elapsed: Duration, finisherID: String? = nil) {
        self.rendererID = rendererID
        self.outputURL = outputURL
        self.elapsed = elapsed
        self.finisherID = finisherID
    }
}

public enum RendererCapability: String, Codable, Hashable, Sendable {
    case deterministicLayers, imageEdit, segmentation, depth, videoGeneration, upscaling
}

public protocol ShotRenderer: Sendable {
    var id: String { get }
    var displayName: String { get }
    var capabilities: Set<RendererCapability> { get }
    func canRender(_ request: RenderRequest) async -> Bool
    func render(_ request: RenderRequest) async throws -> RenderResult
}

public enum RenderError: LocalizedError {
    case shotNotFound(UUID)
    case noRenderer
    case rendererNotFound(String)
    case unsupportedRequest(String)

    public var errorDescription: String? {
        switch self {
        case .shotNotFound(let id): "Shot not found: \(id)"
        case .noRenderer: "No compatible renderer is registered."
        case .rendererNotFound(let id): "Renderer not found: \(id)"
        case .unsupportedRequest(let reason): reason
        }
    }
}

public actor RenderRouter {
    private var renderers: [String: any ShotRenderer] = [:]
    private var registrationOrder: [String] = []

    public init() {}

    public func register(_ renderer: any ShotRenderer) {
        if renderers[renderer.id] == nil { registrationOrder.append(renderer.id) }
        renderers[renderer.id] = renderer
    }

    public func availableRenderers() -> [(id: String, name: String)] {
        renderers.values.map { ($0.id, $0.displayName) }.sorted { $0.name < $1.name }
    }

    public func renderer(for request: RenderRequest) async throws -> any ShotRenderer {
        guard let shot = request.project.shots.first(where: { $0.id == request.shotID }) else {
            throw RenderError.shotNotFound(request.shotID)
        }
        var required: Set<RendererCapability> = shot.layers.contains { $0.depth != nil } ? [.depth] : []
        if !shot.motionPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            required.insert(.videoGeneration)
        }
        if let preferred = shot.preferredRendererID {
            guard let renderer = renderers[preferred] else { throw RenderError.rendererNotFound(preferred) }
            guard renderer.capabilities.isSuperset(of: required) else {
                let names = required.subtracting(renderer.capabilities).map(\.rawValue).sorted().joined(separator: ", ")
                throw RenderError.unsupportedRequest("The selected renderer does not support: \(names).")
            }
            if await renderer.canRender(request) { return renderer }
            throw RenderError.unsupportedRequest("The selected renderer cannot process this shot. Check its inputs and installation.")
        }
        var best: (renderer: any ShotRenderer, score: Int)?
        for id in registrationOrder {
            guard let renderer = renderers[id], await renderer.canRender(request) else { continue }
            guard renderer.capabilities.isSuperset(of: required) else { continue }
            let score = renderer.capabilities.intersection(required).count
            if best == nil || score > best!.score { best = (renderer, score) }
        }
        if let best { return best.renderer }
        throw RenderError.noRenderer
    }
}

public actor ShotEngine {
    private let router: RenderRouter

    public init(router: RenderRouter) { self.router = router }

    public func render(_ request: RenderRequest) async throws -> RenderResult {
        let renderer = try await router.renderer(for: request)
        return try await renderer.render(request)
    }
}

/// Keeps the editor runnable before ML backends are installed. It writes a render manifest,
/// which also serves as the stable handoff contract for future MLX/Core ML adapters.
public struct ManifestRenderer: ShotRenderer {
    public let id = "local.manifest"
    public let displayName = "Local Manifest Preview"
    public let capabilities: Set<RendererCapability> = [.deterministicLayers]

    public init() {}
    public func canRender(_ request: RenderRequest) async -> Bool { true }

    public func render(_ request: RenderRequest) async throws -> RenderResult {
        let clock = ContinuousClock()
        let started = clock.now
        let manifest = try RenderPlanCompiler().compile(request)
        try FileManager.default.createDirectory(at: request.outputDirectory, withIntermediateDirectories: true)
        let output = request.outputDirectory.appending(path: "\(request.shotID)-\(request.quality.rawValue)-\(UUID()).json")
        try JSONEncoder.rss.encode(manifest).write(to: output, options: .atomic)
        return RenderResult(rendererID: id, outputURL: output, elapsed: started.duration(to: clock.now))
    }
}
