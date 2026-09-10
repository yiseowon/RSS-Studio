import Foundation

public struct FrameRate: Codable, Hashable, Sendable {
    public var numerator: Int
    public var denominator: Int

    public init(_ numerator: Int = 24, denominator: Int = 1) {
        precondition(numerator > 0 && denominator > 0)
        self.numerator = numerator
        self.denominator = denominator
    }

    public var value: Double { Double(numerator) / Double(denominator) }
}

public struct Canvas: Codable, Hashable, Sendable {
    public var width: Int
    public var height: Int

    public init(width: Int = 1920, height: Int = 1080) {
        precondition(width > 0 && height > 0)
        self.width = width
        self.height = height
    }
}

public enum LockPolicy: String, Codable, CaseIterable, Sendable {
    case hardPixel = "HARD_PIXEL"
    case layer = "LAYER"
    case structure = "STRUCTURE"
    case identity = "IDENTITY"
    case style = "STYLE"
    case free = "FREE"
}

public struct AssetReference: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var relativePath: String

    public init(id: UUID = UUID(), name: String, relativePath: String) {
        self.id = id
        self.name = name
        self.relativePath = relativePath
    }
}

public enum ReferenceApproval: String, Codable, CaseIterable, Sendable {
    case generated, approved, rejected
}

public enum ReferenceRole: String, Codable, CaseIterable, Sendable {
    case front, threeQuarter, side, back, fullBody, face, expression, costume, color, environment, style, other
}

public struct BibleReference: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID { asset.id }
    public var asset: AssetReference
    public var role: ReferenceRole
    public var approval: ReferenceApproval
    public var notes: String

    public init(asset: AssetReference, role: ReferenceRole = .other, approval: ReferenceApproval = .generated, notes: String = "") {
        self.asset = asset
        self.role = role
        self.approval = approval
        self.notes = notes
    }
}

public struct CharacterAppearance: Codable, Hashable, Sendable {
    public var hair: String
    public var face: String
    public var body: String
    public var accessories: [String]

    public init(hair: String = "", face: String = "", body: String = "", accessories: [String] = []) {
        self.hair = hair
        self.face = face
        self.body = body
        self.accessories = accessories
    }
}

public struct StructuredCharacterAsset: Codable, Hashable, Sendable {
    public var semanticLayers: [AssetReference]
    public var depth: AssetReference?
    public var rig: AssetReference?
    public var mesh: AssetReference?

    public init(semanticLayers: [AssetReference] = [], depth: AssetReference? = nil, rig: AssetReference? = nil, mesh: AssetReference? = nil) {
        self.semanticLayers = semanticLayers
        self.depth = depth
        self.rig = rig
        self.mesh = mesh
    }
}

public struct ModelBindings: Codable, Hashable, Sendable {
    public var imageIdentityAdapter: String?
    public var videoIdentityAdapter: String?
    public var styleAdapter: String?

    public init(imageIdentityAdapter: String? = nil, videoIdentityAdapter: String? = nil, styleAdapter: String? = nil) {
        self.imageIdentityAdapter = imageIdentityAdapter
        self.videoIdentityAdapter = videoIdentityAdapter
        self.styleAdapter = styleAdapter
    }
}

public struct CharacterBible: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var description: String
    public var references: [BibleReference]
    public var identityNotes: [String]
    public var appearance: CharacterAppearance
    public var costumes: [String]
    public var expressions: [String]
    public var structuredAsset: StructuredCharacterAsset
    public var models: ModelBindings

    public init(id: UUID = UUID(), name: String, description: String = "", references: [BibleReference] = [], identityNotes: [String] = [], appearance: CharacterAppearance = .init(), costumes: [String] = [], expressions: [String] = [], structuredAsset: StructuredCharacterAsset = .init(), models: ModelBindings = .init()) {
        self.id = id
        self.name = name
        self.description = description
        self.references = references
        self.identityNotes = identityNotes
        self.appearance = appearance
        self.costumes = costumes
        self.expressions = expressions
        self.structuredAsset = structuredAsset
        self.models = models
    }

    public var approvedReferences: [AssetReference] { references.filter { $0.approval == .approved }.map(\.asset) }
}

public struct LocationBible: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var description: String
    public var references: [BibleReference]
    public var layout: AssetReference?
    public var depth: AssetReference?

    public init(id: UUID = UUID(), name: String, description: String = "", references: [BibleReference] = [], layout: AssetReference? = nil, depth: AssetReference? = nil) {
        self.id = id
        self.name = name
        self.description = description
        self.references = references
        self.layout = layout
        self.depth = depth
    }
}

public struct StyleDimension: Codable, Hashable, Sendable {
    public var notes: String
    public var references: [BibleReference]

    public init(notes: String = "", references: [BibleReference] = []) {
        self.notes = notes
        self.references = references
    }
}

public struct StyleProfile: Codable, Hashable, Sendable {
    public var name: String
    public var analyzedAt: Date
    public var referenceCount: Int
    public var palette: [String]
    public var averageSaturation: Double
    public var averageBrightness: Double
    public var edgeDensity: Double
    public var descriptors: [String]

    public init(name: String = "Project Look", analyzedAt: Date = .now, referenceCount: Int, palette: [String], averageSaturation: Double, averageBrightness: Double, edgeDensity: Double, descriptors: [String]) {
        self.name = name
        self.analyzedAt = analyzedAt
        self.referenceCount = referenceCount
        self.palette = palette
        self.averageSaturation = averageSaturation
        self.averageBrightness = averageBrightness
        self.edgeDensity = edgeDensity
        self.descriptors = descriptors
    }

    public var promptFragment: String {
        let colors = palette.prefix(6).joined(separator: ", ")
        return "Measured traits from the approved style frames: \(descriptors.joined(separator: ", ")). Representative palette: \(colors). Use these measurements to support the actual style image; do not replace its drawing conventions with a generic anime interpretation."
    }
}

public struct StyleBible: Codable, Hashable, Sendable {
    public var characterDesign: StyleDimension
    public var lineArt: StyleDimension
    public var coloring: StyleDimension
    public var shading: StyleDimension
    public var backgroundArt: StyleDimension
    public var lighting: StyleDimension
    public var motion: StyleDimension
    public var compositing: StyleDimension
    public var profile: StyleProfile?

    public init(characterDesign: StyleDimension = .init(), lineArt: StyleDimension = .init(), coloring: StyleDimension = .init(), shading: StyleDimension = .init(), backgroundArt: StyleDimension = .init(), lighting: StyleDimension = .init(), motion: StyleDimension = .init(), compositing: StyleDimension = .init(), profile: StyleProfile? = nil) {
        self.characterDesign = characterDesign
        self.lineArt = lineArt
        self.coloring = coloring
        self.shading = shading
        self.backgroundArt = backgroundArt
        self.lighting = lighting
        self.motion = motion
        self.compositing = compositing
        self.profile = profile
    }

    public var dimensions: [StyleDimension] { [characterDesign, lineArt, coloring, shading, backgroundArt, lighting, motion, compositing] }

    public var approvedProductionReferences: [AssetReference] {
        [compositing, backgroundArt, lineArt, coloring, shading, characterDesign, lighting, motion]
            .flatMap(\.references)
            .filter { $0.approval == .approved }
            .map(\.asset)
            .reduce(into: []) { result, asset in
                if !result.contains(where: { $0.relativePath == asset.relativePath }) { result.append(asset) }
            }
    }
}

public enum LayerKind: String, Codable, CaseIterable, Sendable {
    case character, background, prop, effect, adjustment
}

public struct ImageEditRecipe: Codable, Hashable, Sendable {
    public var processorID: String
    public var model: String
    public var prompt: String
    public var steps: Int
    public var guidance: Double
    public var seed: Int
    public var reference: AssetReference?
    public var secondaryReference: AssetReference?
    public var source: AssetReference?
    public var styleReference: AssetReference?
    public var composedPrompt: String?
    public var width: Int?
    public var height: Int?

    public init(processorID: String, model: String, prompt: String, steps: Int, guidance: Double, seed: Int, reference: AssetReference? = nil) {
        self.processorID = processorID
        self.model = model
        self.prompt = prompt
        self.steps = steps
        self.guidance = guidance
        self.seed = seed
        self.reference = reference
        self.secondaryReference = nil
    }
}

public struct Layer: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: LayerKind
    public var source: AssetReference?
    public var lockPolicy: LockPolicy
    public var isVisible: Bool
    public var opacity: Double
    public var mask: AssetReference?
    public var depth: AssetReference?
    public var maskPoints: [MaskPoint]
    public var approval: ReferenceApproval?
    public var imageEditRecipe: ImageEditRecipe?
    /// The CharacterBible or LocationBible represented by this layer. The layer kind
    /// determines which collection owns the identifier.
    public var bibleID: UUID?
    /// A second CharacterBible represented inside the same composed character image.
    public var secondaryBibleID: UUID?

    public init(id: UUID = UUID(), name: String, kind: LayerKind, source: AssetReference? = nil, lockPolicy: LockPolicy = .free, isVisible: Bool = true, opacity: Double = 1, mask: AssetReference? = nil, depth: AssetReference? = nil, maskPoints: [MaskPoint] = [], approval: ReferenceApproval? = nil, imageEditRecipe: ImageEditRecipe? = nil, bibleID: UUID? = nil, secondaryBibleID: UUID? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.source = source
        self.lockPolicy = lockPolicy
        self.isVisible = isVisible
        self.opacity = min(max(opacity, 0), 1)
        self.mask = mask
        self.depth = depth
        self.maskPoints = maskPoints
        self.approval = approval
        self.imageEditRecipe = imageEditRecipe
        self.bibleID = bibleID
        self.secondaryBibleID = secondaryBibleID
    }

    private enum CodingKeys: String, CodingKey { case id, name, kind, source, lockPolicy, isVisible, opacity, mask, depth, maskPoints, approval, imageEditRecipe, bibleID, secondaryBibleID }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        kind = try values.decode(LayerKind.self, forKey: .kind)
        source = try values.decodeIfPresent(AssetReference.self, forKey: .source)
        lockPolicy = try values.decode(LockPolicy.self, forKey: .lockPolicy)
        isVisible = try values.decode(Bool.self, forKey: .isVisible)
        opacity = try values.decode(Double.self, forKey: .opacity)
        mask = try values.decodeIfPresent(AssetReference.self, forKey: .mask)
        depth = try values.decodeIfPresent(AssetReference.self, forKey: .depth)
        maskPoints = try values.decodeIfPresent([MaskPoint].self, forKey: .maskPoints) ?? []
        approval = try values.decodeIfPresent(ReferenceApproval.self, forKey: .approval)
        imageEditRecipe = try values.decodeIfPresent(ImageEditRecipe.self, forKey: .imageEditRecipe)
        bibleID = try values.decodeIfPresent(UUID.self, forKey: .bibleID)
        secondaryBibleID = try values.decodeIfPresent(UUID.self, forKey: .secondaryBibleID)
    }
}

public enum Interpolation: String, Codable, CaseIterable, Sendable {
    case hold, linear, easeInOut
}

public struct Keyframe: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var frame: Int
    public var values: [String: Double]
    public var interpolation: Interpolation

    public init(id: UUID = UUID(), frame: Int, values: [String: Double], interpolation: Interpolation = .linear) {
        precondition(frame >= 0)
        self.id = id
        self.frame = frame
        self.values = values
        self.interpolation = interpolation
    }
}

public enum TrackTarget: Codable, Hashable, Sendable {
    case layer(UUID)
    case camera
    case worldTime
}

public struct Track: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var target: TrackTarget
    public var keyframes: [Keyframe]

    public init(id: UUID = UUID(), name: String, target: TrackTarget, keyframes: [Keyframe] = []) {
        self.id = id
        self.name = name
        self.target = target
        self.keyframes = keyframes
    }

    public init(id: UUID = UUID(), name: String, layerID: UUID, keyframes: [Keyframe] = []) {
        self.init(id: id, name: name, target: .layer(layerID), keyframes: keyframes)
    }

    public func values(at frame: Int) -> [String: Double] {
        let sorted = keyframes.sorted { $0.frame < $1.frame }
        guard let first = sorted.first else { return [:] }
        guard frame > first.frame else { return first.values }
        guard let upperIndex = sorted.firstIndex(where: { $0.frame >= frame }) else { return sorted.last!.values }
        let upper = sorted[upperIndex]
        if upper.frame == frame { return upper.values }
        let lower = sorted[upperIndex - 1]
        guard lower.interpolation != .hold else { return lower.values }
        var amount = Double(frame - lower.frame) / Double(upper.frame - lower.frame)
        if lower.interpolation == .easeInOut { amount = amount * amount * (3 - 2 * amount) }
        return Set(lower.values.keys).union(upper.values.keys).reduce(into: [:]) { result, key in
            let start = lower.values[key] ?? upper.values[key] ?? 0
            let end = upper.values[key] ?? start
            result[key] = start + (end - start) * amount
        }
    }

    public mutating func setKeyframe(_ keyframe: Keyframe) {
        keyframes.removeAll { $0.frame == keyframe.frame }
        keyframes.append(keyframe)
        keyframes.sort { $0.frame < $1.frame }
    }

    public mutating func removeKeyframe(at frame: Int) {
        keyframes.removeAll { $0.frame == frame }
    }
}

public struct Exposure: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var layerID: UUID
    public var startFrame: Int
    public var frameCount: Int
    public var drawing: AssetReference?

    public init(id: UUID = UUID(), layerID: UUID, startFrame: Int, frameCount: Int = 1, drawing: AssetReference? = nil) {
        precondition(startFrame >= 0 && frameCount > 0)
        self.id = id
        self.layerID = layerID
        self.startFrame = startFrame
        self.frameCount = frameCount
        self.drawing = drawing
    }
}

public struct XSheet: Codable, Hashable, Sendable {
    public var exposures: [Exposure]
    public init(exposures: [Exposure] = []) { self.exposures = exposures }

    public func drawing(for layerID: UUID, at frame: Int) -> AssetReference? {
        exposures.first {
            $0.layerID == layerID && $0.startFrame <= frame && frame < $0.startFrame + $0.frameCount
        }?.drawing
    }

    public mutating func setExposure(layerID: UUID, startFrame: Int, frameCount: Int, drawing: AssetReference?) {
        let endFrame = startFrame + frameCount
        exposures.removeAll {
            $0.layerID == layerID && $0.startFrame < endFrame && startFrame < $0.startFrame + $0.frameCount
        }
        exposures.append(Exposure(layerID: layerID, startFrame: startFrame, frameCount: frameCount, drawing: drawing))
    }

    public mutating func removeExposure(_ id: UUID) {
        exposures.removeAll { $0.id == id }
    }
}

public struct InteractionConstraint: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var subjectLayerID: UUID
    public var subjectAnchor: String
    public var objectLayerID: UUID
    public var objectAnchor: String
    public var startFrame: Int
    public var endFrame: Int
    public var maintainsContact: Bool

    public init(id: UUID = UUID(), subjectLayerID: UUID, subjectAnchor: String, objectLayerID: UUID, objectAnchor: String, startFrame: Int, endFrame: Int, maintainsContact: Bool = true) {
        self.id = id
        self.subjectLayerID = subjectLayerID
        self.subjectAnchor = subjectAnchor
        self.objectLayerID = objectLayerID
        self.objectAnchor = objectAnchor
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.maintainsContact = maintainsContact
    }
}

public struct AudioClip: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var source: AssetReference
    public var startFrame: Int
    public var frameCount: Int
    public var gain: Double
    public var isMuted: Bool

    public init(id: UUID = UUID(), name: String, source: AssetReference, startFrame: Int, frameCount: Int, gain: Double = 1, isMuted: Bool = false) {
        self.id = id
        self.name = name
        self.source = source
        self.startFrame = startFrame
        self.frameCount = frameCount
        self.gain = max(gain, 0)
        self.isMuted = isMuted
    }
}

public struct VisemeCue: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var frame: Int
    public var shape: String
    public var weight: Double

    public init(id: UUID = UUID(), frame: Int, shape: String, weight: Double = 1) {
        self.id = id
        self.frame = frame
        self.shape = shape
        self.weight = min(max(weight, 0), 1)
    }
}

public struct DialogueCue: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var characterID: UUID?
    public var text: String
    public var language: String
    public var startFrame: Int
    public var endFrame: Int
    public var audioClipID: UUID?
    public var visemes: [VisemeCue]

    public init(id: UUID = UUID(), characterID: UUID? = nil, text: String, language: String = "ko", startFrame: Int, endFrame: Int, audioClipID: UUID? = nil, visemes: [VisemeCue] = []) {
        self.id = id
        self.characterID = characterID
        self.text = text
        self.language = language
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.audioClipID = audioClipID
        self.visemes = visemes
    }
}

public struct Take: Codable, Hashable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable { case queued, rendering, completed, failed }

    public var id: UUID
    public var number: Int
    public var rendererID: String
    public var createdAt: Date
    public var status: Status
    public var outputRelativePath: String?
    public var notes: String
    public var isPromoted: Bool
    public var renderPlan: RenderPlan?
    public var parentTakeID: UUID?
    public var qualityReport: VideoQualityReport?
    public var patchedRange: FrameRange?
    public var patchContinuity: PatchContinuityReport?
    public var identityReport: VisualIdentityReport?

    public init(id: UUID = UUID(), number: Int, rendererID: String, createdAt: Date = .now, status: Status = .queued, outputRelativePath: String? = nil, notes: String = "", isPromoted: Bool = false, renderPlan: RenderPlan? = nil, parentTakeID: UUID? = nil, qualityReport: VideoQualityReport? = nil, patchedRange: FrameRange? = nil, patchContinuity: PatchContinuityReport? = nil, identityReport: VisualIdentityReport? = nil) {
        self.id = id
        self.number = number
        self.rendererID = rendererID
        self.createdAt = createdAt
        self.status = status
        self.outputRelativePath = outputRelativePath
        self.notes = notes
        self.isPromoted = isPromoted
        self.renderPlan = renderPlan
        self.parentTakeID = parentTakeID
        self.qualityReport = qualityReport
        self.patchedRange = patchedRange
        self.patchContinuity = patchContinuity
        self.identityReport = identityReport
    }

    private enum CodingKeys: String, CodingKey { case id, number, rendererID, createdAt, status, outputRelativePath, notes, isPromoted, renderPlan, parentTakeID, qualityReport, patchedRange, patchContinuity, identityReport }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        number = try values.decode(Int.self, forKey: .number)
        rendererID = try values.decode(String.self, forKey: .rendererID)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        status = try values.decode(Status.self, forKey: .status)
        outputRelativePath = try values.decodeIfPresent(String.self, forKey: .outputRelativePath)
        notes = try values.decodeIfPresent(String.self, forKey: .notes) ?? ""
        isPromoted = try values.decodeIfPresent(Bool.self, forKey: .isPromoted) ?? false
        renderPlan = try values.decodeIfPresent(RenderPlan.self, forKey: .renderPlan)
        parentTakeID = try values.decodeIfPresent(UUID.self, forKey: .parentTakeID)
        qualityReport = try values.decodeIfPresent(VideoQualityReport.self, forKey: .qualityReport)
        patchedRange = try values.decodeIfPresent(FrameRange.self, forKey: .patchedRange)
        patchContinuity = try values.decodeIfPresent(PatchContinuityReport.self, forKey: .patchContinuity)
        identityReport = try values.decodeIfPresent(VisualIdentityReport.self, forKey: .identityReport)
    }
}

public enum VideoGenerationQuality: String, Codable, CaseIterable, Sendable {
    case fast, balanced, high
}

public enum TakeQualityStandard: String, Codable, CaseIterable, Sendable {
    case relaxed, standard, strict

    public var displayName: String {
        switch self { case .relaxed: "Flexible"; case .standard: "Production"; case .strict: "Strict" }
    }

    public var minimumFrameChange: Double {
        switch self { case .relaxed: 0.003; case .standard: 0.006; case .strict: 0.012 }
    }

    public var maximumStillRatio: Double {
        switch self { case .relaxed: 0.95; case .standard: 0.9; case .strict: 0.75 }
    }

    public var maximumBrightnessJumps: Int {
        switch self { case .relaxed: 3; case .standard: 2; case .strict: 1 }
    }

    public var maximumCompositionDrift: Double {
        switch self { case .relaxed: 0.32; case .standard: 0.24; case .strict: 0.16 }
    }

    public var maximumSubjectDrift: Double {
        switch self { case .relaxed: 0.42; case .standard: 0.32; case .strict: 0.24 }
    }
}

public enum PerformanceBeatKind: String, Codable, CaseIterable, Sendable {
    case blink, expression, gaze, gesture, secondaryMotion
}

public struct PerformanceBeat: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var frame: Int
    public var kind: PerformanceBeatKind
    public var instruction: String
    public var characterBibleID: UUID?

    public init(id: UUID = UUID(), frame: Int, kind: PerformanceBeatKind, instruction: String, characterBibleID: UUID? = nil) {
        self.id = id
        self.frame = frame
        self.kind = kind
        self.instruction = instruction
        self.characterBibleID = characterBibleID
    }
}

public struct Shot: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var frameCount: Int
    public var layers: [Layer]
    public var tracks: [Track]
    public var xSheet: XSheet
    public var constraints: [InteractionConstraint]
    public var audioClips: [AudioClip]
    public var dialogueCues: [DialogueCue]
    public var motionPrompt: String
    public var motionSeed: Int
    public var motionQuality: VideoGenerationQuality
    public var performanceBeats: [PerformanceBeat]
    public var takes: [Take]
    public var preferredRendererID: String?
    public var qualityStandard: TakeQualityStandard

    public init(id: UUID = UUID(), name: String, frameCount: Int = 48, layers: [Layer] = [], tracks: [Track] = [], xSheet: XSheet = .init(), constraints: [InteractionConstraint] = [], audioClips: [AudioClip] = [], dialogueCues: [DialogueCue] = [], motionPrompt: String = "", motionSeed: Int = 0, motionQuality: VideoGenerationQuality = .balanced, performanceBeats: [PerformanceBeat] = [], takes: [Take] = [], preferredRendererID: String? = nil, qualityStandard: TakeQualityStandard = .relaxed) {
        precondition(frameCount > 0)
        self.id = id
        self.name = name
        self.frameCount = frameCount
        self.layers = layers
        self.tracks = tracks
        self.xSheet = xSheet
        self.constraints = constraints
        self.audioClips = audioClips
        self.dialogueCues = dialogueCues
        self.motionPrompt = motionPrompt
        self.motionSeed = motionSeed
        self.motionQuality = motionQuality
        self.performanceBeats = performanceBeats
        self.takes = takes
        self.preferredRendererID = preferredRendererID
        self.qualityStandard = qualityStandard
    }

    private enum CodingKeys: String, CodingKey { case id, name, frameCount, layers, tracks, xSheet, constraints, audioClips, dialogueCues, motionPrompt, motionSeed, motionQuality, performanceBeats, takes, preferredRendererID, qualityStandard }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        frameCount = try values.decode(Int.self, forKey: .frameCount)
        layers = try values.decodeIfPresent([Layer].self, forKey: .layers) ?? []
        tracks = try values.decodeIfPresent([Track].self, forKey: .tracks) ?? []
        xSheet = try values.decodeIfPresent(XSheet.self, forKey: .xSheet) ?? .init()
        constraints = try values.decodeIfPresent([InteractionConstraint].self, forKey: .constraints) ?? []
        audioClips = try values.decodeIfPresent([AudioClip].self, forKey: .audioClips) ?? []
        dialogueCues = try values.decodeIfPresent([DialogueCue].self, forKey: .dialogueCues) ?? []
        motionPrompt = try values.decodeIfPresent(String.self, forKey: .motionPrompt) ?? ""
        motionSeed = try values.decodeIfPresent(Int.self, forKey: .motionSeed) ?? 0
        motionQuality = try values.decodeIfPresent(VideoGenerationQuality.self, forKey: .motionQuality) ?? .balanced
        performanceBeats = try values.decodeIfPresent([PerformanceBeat].self, forKey: .performanceBeats) ?? []
        takes = try values.decodeIfPresent([Take].self, forKey: .takes) ?? []
        preferredRendererID = try values.decodeIfPresent(String.self, forKey: .preferredRendererID)
        qualityStandard = try values.decodeIfPresent(TakeQualityStandard.self, forKey: .qualityStandard) ?? .relaxed
    }

    public mutating func promoteTake(_ id: UUID) {
        guard takes.contains(where: { $0.id == id && $0.status == .completed }) else { return }
        for index in takes.indices { takes[index].isPromoted = takes[index].id == id }
    }

    public var exportablePromotedTake: Take? {
        takes.first { $0.isPromoted && $0.status == .completed && $0.outputRelativePath != nil }
    }

    public func duplicated(name: String? = nil) -> Shot {
        let layerIDs = Dictionary(uniqueKeysWithValues: layers.map { ($0.id, UUID()) })
        var copiedLayers = layers
        for index in copiedLayers.indices { copiedLayers[index].id = layerIDs[copiedLayers[index].id]! }

        let copiedTracks = tracks.map { track in
            var copy = track
            copy.id = UUID()
            copy.keyframes = copy.keyframes.map { keyframe in
                var keyframe = keyframe
                keyframe.id = UUID()
                return keyframe
            }
            if case .layer(let oldID) = copy.target, let newID = layerIDs[oldID] { copy.target = .layer(newID) }
            return copy
        }
        let copiedXSheet = XSheet(exposures: xSheet.exposures.compactMap { exposure in
            guard let layerID = layerIDs[exposure.layerID] else { return nil }
            return Exposure(layerID: layerID, startFrame: exposure.startFrame, frameCount: exposure.frameCount, drawing: exposure.drawing)
        })
        let copiedConstraints = constraints.compactMap { constraint -> InteractionConstraint? in
            guard let subject = layerIDs[constraint.subjectLayerID], let object = layerIDs[constraint.objectLayerID] else { return nil }
            return InteractionConstraint(subjectLayerID: subject, subjectAnchor: constraint.subjectAnchor, objectLayerID: object, objectAnchor: constraint.objectAnchor, startFrame: constraint.startFrame, endFrame: constraint.endFrame, maintainsContact: constraint.maintainsContact)
        }
        let copiedAudio = audioClips.map { AudioClip(name: $0.name, source: $0.source, startFrame: $0.startFrame, frameCount: $0.frameCount, gain: $0.gain, isMuted: $0.isMuted) }
        let audioIDs = Dictionary(uniqueKeysWithValues: zip(audioClips.map(\.id), copiedAudio.map(\.id)))
        let copiedDialogue = dialogueCues.map { cue in
            DialogueCue(characterID: cue.characterID, text: cue.text, language: cue.language, startFrame: cue.startFrame, endFrame: cue.endFrame, audioClipID: cue.audioClipID.flatMap { audioIDs[$0] }, visemes: cue.visemes.map { VisemeCue(frame: $0.frame, shape: $0.shape, weight: $0.weight) })
        }
        return Shot(
            name: name ?? "\(self.name) Copy",
            frameCount: frameCount,
            layers: copiedLayers,
            tracks: copiedTracks,
            xSheet: copiedXSheet,
            constraints: copiedConstraints,
            audioClips: copiedAudio,
            dialogueCues: copiedDialogue,
            motionPrompt: motionPrompt,
            motionSeed: motionSeed,
            motionQuality: motionQuality,
            performanceBeats: performanceBeats.map { PerformanceBeat(frame: $0.frame, kind: $0.kind, instruction: $0.instruction, characterBibleID: $0.characterBibleID) },
            preferredRendererID: preferredRendererID,
            qualityStandard: qualityStandard
        )
    }

    @discardableResult
    public mutating func duplicateLayer(_ id: UUID) -> UUID? {
        guard let index = layers.firstIndex(where: { $0.id == id }) else { return nil }
        var layer = layers[index]
        layer.id = UUID()
        layer.name += " Copy"
        layers.insert(layer, at: index + 1)
        tracks += tracks.filter {
            if case .layer(let layerID) = $0.target { return layerID == id }
            return false
        }.map { track in
            var copy = track
            copy.id = UUID()
            copy.target = .layer(layer.id)
            copy.keyframes = copy.keyframes.map { keyframe in
                var keyframe = keyframe
                keyframe.id = UUID()
                return keyframe
            }
            return copy
        }
        xSheet.exposures += xSheet.exposures.filter { $0.layerID == id }.map {
            Exposure(layerID: layer.id, startFrame: $0.startFrame, frameCount: $0.frameCount, drawing: $0.drawing)
        }
        return layer.id
    }

    public mutating func removeLayer(_ id: UUID) {
        layers.removeAll { $0.id == id }
        tracks.removeAll {
            if case .layer(let layerID) = $0.target { return layerID == id }
            return false
        }
        xSheet.exposures.removeAll { $0.layerID == id }
        constraints.removeAll { $0.subjectLayerID == id || $0.objectLayerID == id }
    }

    public mutating func resize(to newFrameCount: Int) {
        precondition(newFrameCount > 0)
        frameCount = newFrameCount
        for index in tracks.indices {
            tracks[index].keyframes.removeAll { $0.frame >= newFrameCount }
        }
        xSheet.exposures.removeAll { $0.startFrame >= newFrameCount }
        for index in xSheet.exposures.indices {
            xSheet.exposures[index].frameCount = min(xSheet.exposures[index].frameCount, newFrameCount - xSheet.exposures[index].startFrame)
        }
        constraints.removeAll { $0.startFrame >= newFrameCount }
        for index in constraints.indices {
            constraints[index].endFrame = min(constraints[index].endFrame, newFrameCount - 1)
        }
        audioClips.removeAll { $0.startFrame >= newFrameCount }
        let survivingAudio = Set(audioClips.map(\.id))
        for index in dialogueCues.indices {
            if let id = dialogueCues[index].audioClipID, !survivingAudio.contains(id) { dialogueCues[index].audioClipID = nil }
        }
        for index in audioClips.indices {
            audioClips[index].frameCount = min(audioClips[index].frameCount, newFrameCount - audioClips[index].startFrame)
        }
        dialogueCues.removeAll { $0.startFrame >= newFrameCount }
        for index in dialogueCues.indices {
            let endFrame = min(dialogueCues[index].endFrame, newFrameCount - 1)
            dialogueCues[index].endFrame = endFrame
            dialogueCues[index].visemes.removeAll { $0.frame > endFrame }
        }
        performanceBeats.removeAll { $0.frame >= newFrameCount }
    }

    public mutating func removeAudioClip(_ id: UUID) {
        audioClips.removeAll { $0.id == id }
        for index in dialogueCues.indices where dialogueCues[index].audioClipID == id {
            dialogueCues[index].audioClipID = nil
        }
    }

    public mutating func moveAudioClip(_ id: UUID, to frame: Int) {
        guard let index = audioClips.firstIndex(where: { $0.id == id }) else { return }
        audioClips[index].startFrame = min(max(frame, 0), frameCount - 1)
        audioClips[index].frameCount = min(audioClips[index].frameCount, frameCount - audioClips[index].startFrame)
    }

    public func keyframeFrames(for layerID: UUID?) -> [Int] {
        let relevant = tracks.filter { track in
            if track.target == .camera { return true }
            if case .layer(let id) = track.target { return id == layerID }
            return false
        }
        return Array(Set(relevant.flatMap { $0.keyframes.map(\.frame) })).sorted()
    }
}

public struct RSSProject: Codable, Hashable, Sendable, Identifiable {
    public static let currentSchemaVersion = 1

    public var id: UUID
    public var schemaVersion: Int
    public var name: String
    public var canvas: Canvas
    public var frameRate: FrameRate
    public var characters: [CharacterBible]
    public var locations: [LocationBible]
    public var style: StyleBible
    public var shots: [Shot]

    public init(id: UUID = UUID(), name: String, canvas: Canvas = .init(), frameRate: FrameRate = .init(), characters: [CharacterBible] = [], locations: [LocationBible] = [], style: StyleBible = .init(), shots: [Shot] = []) {
        self.id = id
        self.schemaVersion = Self.currentSchemaVersion
        self.name = name
        self.canvas = canvas
        self.frameRate = frameRate
        self.characters = characters
        self.locations = locations
        self.style = style
        self.shots = shots
    }
}

public enum ProjectValidationError: LocalizedError, Equatable {
    case invalidData(String)
    case invalidShotDuration(shot: String, seconds: Double)
    case missingLayerReference(track: String)
    case exposureOutsideShot(shot: String)
    case overlappingExposures(shot: String)
    case invalidConstraint(shot: String)
    case multiplePromotedTakes(shot: String)
    case invalidAudioClip(shot: String)
    case invalidDialogueCue(shot: String)

    public var errorDescription: String? {
        switch self {
        case .invalidData(let message): message
        case .invalidShotDuration(let shot, let seconds):
            "\(shot) is \(seconds.formatted()) seconds; shots must be 2–10 seconds."
        case .missingLayerReference(let track):
            "Track \(track) references a layer that does not exist."
        case .exposureOutsideShot(let shot):
            "An exposure in \(shot) extends beyond the shot."
        case .overlappingExposures(let shot):
            "Two exposures overlap on the same layer in \(shot)."
        case .invalidConstraint(let shot):
            "An interaction constraint in \(shot) has invalid layers or timing."
        case .multiplePromotedTakes(let shot):
            "\(shot) has more than one promoted take."
        case .invalidAudioClip(let shot):
            "An audio clip in \(shot) is outside the shot duration."
        case .invalidDialogueCue(let shot):
            "A dialogue cue in \(shot) has invalid timing or references."
        }
    }
}

public extension RSSProject {
    func validate() throws {
        guard (1...16384).contains(canvas.width), (1...16384).contains(canvas.height),
              (1...240000).contains(frameRate.numerator), (1...10000).contains(frameRate.denominator),
              frameRate.value >= 1, frameRate.value <= 240 else {
            throw ProjectValidationError.invalidData("Invalid canvas or frame rate.")
        }
        func unique(_ ids: [UUID]) throws {
            guard Set(ids).count == ids.count else { throw ProjectValidationError.invalidData("Duplicate object identifiers in project.") }
        }
        try unique(shots.map(\.id)); try unique(characters.map(\.id)); try unique(locations.map(\.id))
        try unique(shots.flatMap { $0.takes.map(\.id) })
        for shot in shots {
            try unique(shot.layers.map(\.id)); try unique(shot.tracks.map(\.id)); try unique(shot.takes.map(\.id))
            try unique(shot.audioClips.map(\.id)); try unique(shot.dialogueCues.map(\.id))
            guard shot.layers.allSatisfy({ $0.opacity.isFinite && (0...1).contains($0.opacity) }),
                  shot.tracks.allSatisfy({ track in
                      Set(track.keyframes.map(\.frame)).count == track.keyframes.count && track.keyframes.allSatisfy { $0.frame >= 0 && $0.frame < shot.frameCount && $0.values.values.allSatisfy(\.isFinite) }
                  }), shot.performanceBeats.allSatisfy({ $0.frame >= 0 && $0.frame < shot.frameCount }) else {
                throw ProjectValidationError.invalidData("Invalid layer, keyframe, or performance timing in \(shot.name).")
            }
            let seconds = Double(shot.frameCount) / frameRate.value
            guard (2...10).contains(seconds) else {
                throw ProjectValidationError.invalidShotDuration(shot: shot.name, seconds: seconds)
            }
            let layerIDs = Set(shot.layers.map(\.id))
            let characterIDs = Set(characters.map(\.id))
            let locationIDs = Set(locations.map(\.id))
            guard shot.performanceBeats.allSatisfy({ $0.characterBibleID.map(characterIDs.contains) ?? true }) else {
                throw ProjectValidationError.invalidData("Performance beat references an unknown character Bible")
            }
            guard shot.layers.allSatisfy({ layer in
                if let bibleID = layer.bibleID {
                    switch layer.kind {
                    case .character where !characterIDs.contains(bibleID): return false
                    case .background where !locationIDs.contains(bibleID): return false
                    case .prop, .effect, .adjustment: return false
                    default: break
                    }
                }
                guard let secondary = layer.secondaryBibleID else { return true }
                return layer.kind == .character && layer.bibleID != nil && secondary != layer.bibleID && characterIDs.contains(secondary)
            }) else {
                throw ProjectValidationError.invalidData("A layer in \(shot.name) has an invalid Character or Location Bible link.")
            }
            guard shot.takes.filter(\.isPromoted).count <= 1 else {
                throw ProjectValidationError.multiplePromotedTakes(shot: shot.name)
            }
            let takeIDs = Set(shot.takes.map(\.id))
            guard shot.takes.allSatisfy({ take in
                take.number > 0
                    && (!take.isPromoted || (take.status == .completed && take.outputRelativePath != nil))
                    && (take.parentTakeID == nil || (take.parentTakeID != take.id && takeIDs.contains(take.parentTakeID!)))
                    && (take.patchedRange == nil || (take.patchedRange!.start >= 0 && take.patchedRange!.end < shot.frameCount))
                    && (take.renderPlan == nil || (take.renderPlan!.projectID == id && take.renderPlan!.shotID == shot.id))
            }), Set(shot.takes.map(\.number)).count == shot.takes.count else {
                throw ProjectValidationError.invalidData("Invalid Take state or lineage in \(shot.name).")
            }
            guard shot.audioClips.allSatisfy({ $0.startFrame >= 0 && $0.startFrame <= shot.frameCount && $0.frameCount > 0 && $0.frameCount <= shot.frameCount - $0.startFrame }) else {
                throw ProjectValidationError.invalidAudioClip(shot: shot.name)
            }
            let audioIDs = Set(shot.audioClips.map(\.id))
            guard shot.dialogueCues.allSatisfy({ cue in
                cue.startFrame >= 0 && cue.startFrame <= cue.endFrame && cue.endFrame < shot.frameCount
                    && (cue.audioClipID == nil || audioIDs.contains(cue.audioClipID!))
                    && (cue.characterID == nil || characterIDs.contains(cue.characterID!))
                    && cue.visemes.allSatisfy { cue.startFrame <= $0.frame && $0.frame <= cue.endFrame }
            }) else { throw ProjectValidationError.invalidDialogueCue(shot: shot.name) }
            guard shot.tracks.allSatisfy({ track in
                if case .layer(let id) = track.target { return layerIDs.contains(id) }
                return true
            }) else {
                let track = shot.tracks.first {
                    if case .layer(let id) = $0.target { return !layerIDs.contains(id) }
                    return false
                }!
                throw ProjectValidationError.missingLayerReference(track: track.name)
            }
            guard shot.xSheet.exposures.allSatisfy({
                layerIDs.contains($0.layerID) && $0.startFrame >= 0 && $0.frameCount > 0 && $0.startFrame <= shot.frameCount && $0.frameCount <= shot.frameCount - $0.startFrame
            }) else {
                throw ProjectValidationError.exposureOutsideShot(shot: shot.name)
            }
            for layerID in layerIDs {
                let exposures = shot.xSheet.exposures.filter { $0.layerID == layerID }.sorted { $0.startFrame < $1.startFrame }
                for pair in zip(exposures, exposures.dropFirst()) where pair.0.startFrame + pair.0.frameCount > pair.1.startFrame {
                    throw ProjectValidationError.overlappingExposures(shot: shot.name)
                }
            }
            guard shot.constraints.allSatisfy({
                layerIDs.contains($0.subjectLayerID)
                    && layerIDs.contains($0.objectLayerID)
                    && $0.startFrame >= 0
                    && $0.startFrame <= $0.endFrame
                    && $0.endFrame < shot.frameCount
            }) else {
                throw ProjectValidationError.invalidConstraint(shot: shot.name)
            }
        }
    }
}

public extension RSSProject {
    static var starter: RSSProject {
        let character = Layer(name: "Character", kind: .character, lockPolicy: .identity)
        let background = Layer(name: "Background", kind: .background, lockPolicy: .hardPixel)
        return RSSProject(
            name: "Untitled Anime",
            shots: [Shot(name: "SH010", layers: [character, background])]
        )
    }
}
