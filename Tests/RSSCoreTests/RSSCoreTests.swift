import Foundation
import AVFoundation
import AppKit
import CoreImage
import Testing
@testable import RSSCore

private struct TestVideoFinisher: VideoFinisher {
    let id = "test.finisher"
    let displayName = "Test Finisher"
    let markerURL: URL

    func finish(_ request: VideoFinishRequest) throws {
        try FileManager.default.createDirectory(at: request.outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("ran".utf8).write(to: markerURL)
        try Data("finished".utf8).write(to: request.outputURL)
    }
}

@Test func videoQualityAnalysisDistinguishesStillMotionAndFlicker() {
    let still = VideoQualityAnalyzer.analyze(luminanceSamples: Array(repeating: Array(repeating: 0.4, count: 16), count: 5))
    #expect(!still.hasVisibleMotion)
    #expect(still.stillFrameRatio == 1)

    let moving = VideoQualityAnalyzer.analyze(luminanceSamples: (0..<5).map { frame in
        (0..<16).map { pixel in pixel % 4 == frame % 4 ? 0.9 : 0.1 }
    })
    #expect(moving.hasVisibleMotion)

    let flicker = VideoQualityAnalyzer.analyze(luminanceSamples: [
        Array(repeating: 0.1, count: 16), Array(repeating: 0.9, count: 16),
        Array(repeating: 0.1, count: 16), Array(repeating: 0.9, count: 16)
    ])
    #expect(flicker.hasFlickerRisk)
    #expect(flicker.issueFrames == [1, 2, 3])
    let borderline = VideoQualityAnalyzer.analyze(luminanceSamples: [
        Array(repeating: 0.4, count: 16), Array(repeating: 0.408, count: 16),
        Array(repeating: 0.4, count: 16), Array(repeating: 0.408, count: 16)
    ])
    #expect(!borderline.passes(.strict))
    #expect(borderline.passes(.relaxed))
}

@Test func legacyShotDefaultsToFlexibleQualityStandard() throws {
    let shot = Shot(name: "SH010")
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder.rss.encode(shot)) as? [String: Any])
    object.removeValue(forKey: "qualityStandard")
    let migrated = try JSONDecoder.rss.decode(Shot.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(migrated.qualityStandard == .relaxed)
}

@Test func qualityReportDetectsCompositionAndSubjectDrift() throws {
    let composition = VideoQualityReport(sampledFrames: 12, averageFrameChange: 0.08, stillFrameRatio: 0.1, brightnessJumpCount: 0, compositionDrift: 0.3, subjectDrift: 0.1)
    #expect(composition.hasCompositionDrift(for: .standard))
    #expect(!composition.passes(.standard))
    #expect(composition.passes(.standard, allowsCompositionChange: true))

    let subject = VideoQualityReport(sampledFrames: 12, averageFrameChange: 0.08, stillFrameRatio: 0.1, brightnessJumpCount: 0, compositionDrift: 0.1, subjectDrift: 0.4)
    #expect(subject.hasSubjectDrift(for: .standard))
    #expect(!subject.passes(.standard, allowsCompositionChange: true))

    var legacy = try #require(JSONSerialization.jsonObject(with: JSONEncoder.rss.encode(subject)) as? [String: Any])
    legacy.removeValue(forKey: "compositionDrift")
    legacy.removeValue(forKey: "subjectDrift")
    legacy.removeValue(forKey: "issueFrames")
    let migrated = try JSONDecoder.rss.decode(VideoQualityReport.self, from: JSONSerialization.data(withJSONObject: legacy))
    #expect(migrated.compositionDrift == nil)
    #expect(migrated.issueFrames == nil)
}

@Test func visualIdentityFeaturePrintIsStableForIdenticalFrames() throws {
    let image = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
    let cgImage = try #require(CIContext().createCGImage(image, from: image.extent))
    let report = try VisualIdentityAnalyzer.compare(reference: cgImage, frames: [cgImage, cgImage])
    #expect(report.averageReferenceDistance == 0)
    #expect(report.maximumTemporalDistance == 0)
    #expect(!report.suggestsReview)

    let missingFaces = VisualIdentityReport(sampledFrames: 5, averageReferenceDistance: 2, maximumTemporalDistance: 3, faceDetectedFrames: 2, usedFaceFocus: true)
    #expect(missingFaces.faceDetectionRate == 0.4)
    #expect(missingFaces.suggestsReview)
    #expect(missingFaces.reviewReason?.contains("2/5") == true)

    var legacy = try #require(JSONSerialization.jsonObject(with: JSONEncoder.rss.encode(report)) as? [String: Any])
    legacy.removeValue(forKey: "faceDetectedFrames")
    legacy.removeValue(forKey: "usedFaceFocus")
    legacy.removeValue(forKey: "referenceCount")
    let migrated = try JSONDecoder.rss.decode(VisualIdentityReport.self, from: JSONSerialization.data(withJSONObject: legacy))
    #expect(migrated.faceDetectedFrames == nil)
    #expect(migrated.usedFaceFocus == nil)
    #expect(migrated.referenceCount == nil)
}

@Test func visualIdentityUsesClosestApprovedReference() throws {
    let context = CIContext()
    let redImage = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
    let blueImage = CIImage(color: .blue).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
    let red = try #require(context.createCGImage(redImage, from: redImage.extent))
    let blue = try #require(context.createCGImage(blueImage, from: blueImage.extent))

    let report = try VisualIdentityAnalyzer.compare(references: [red, blue], frames: [blue, blue])
    #expect(report.referenceCount == 2)
    #expect(report.averageReferenceDistance == 0)
    #expect(report.maximumTemporalDistance == 0)
}

@Test func projectRoundTripPreservesProductionData() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let url = root.appending(path: "sample.rssproject")
    var project = RSSProject.starter
    project.characters = [CharacterBible(name: "Mina", identityNotes: ["amber eyes"])]
    project.shots[0].motionSeed = 73
    project.shots[0].motionQuality = .high
    project.shots[0].performanceBeats = [PerformanceBeat(frame: 18, kind: .blink, instruction: "blink once")]
    try ProjectStore().save(project, to: url)
    #expect(try ProjectStore().load(from: url) == project)
}

@Test func routerHonorsShotRendererPreference() async throws {
    let router = RenderRouter()
    await router.register(ManifestRenderer())
    var project = RSSProject.starter
    project.shots[0].preferredRendererID = "local.manifest"
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory)
    let renderer = try await router.renderer(for: request)
    #expect(renderer.id == "local.manifest")
}

@Test func routerPrefersDepthCapableBackendWhenGuidanceExists() async throws {
    let router = RenderRouter()
    await router.register(TestRenderer(id: "plain", capabilities: [.imageEdit]))
    await router.register(TestRenderer(id: "depth", capabilities: [.imageEdit, .depth]))
    var project = RSSProject.starter
    project.shots[0].layers[0].depth = AssetReference(name: "Depth", relativePath: "Assets/depth.png")
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory)
    #expect(try await router.renderer(for: request).id == "depth")
}

@Test func routerPrefersVideoGenerationForDirectedMotion() async throws {
    let router = RenderRouter()
    await router.register(TestRenderer(id: "compositor", capabilities: [.deterministicLayers]))
    await router.register(TestRenderer(id: "video", capabilities: [.videoGeneration]))
    var project = RSSProject.starter
    project.shots[0].motionPrompt = "The character blinks and lifts a cup."
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory)
    #expect(try await router.renderer(for: request).id == "video")
}

@Test func manifestRendererProducesBackendContract() async throws {
    let router = RenderRouter()
    await router.register(ManifestRenderer())
    let engine = ShotEngine(router: router)
    let project = RSSProject.starter
    let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .final, outputDirectory: output)
    let result = try await engine.render(request)
    #expect(FileManager.default.fileExists(atPath: result.outputURL.path))
}

@Test func projectRejectsShotsOutsideProductionDuration() {
    var project = RSSProject.starter
    project.shots[0].frameCount = 24
    #expect(throws: ProjectValidationError.self) { try project.validate() }
}

@Test func storeEncodesAndDecodesDocumentData() throws {
    let project = RSSProject.starter
    let data = try ProjectStore().encode(project)
    #expect(try ProjectStore().decode(data) == project)
}

@Test func lockPoliciesCompileToExplicitRendererInstructions() throws {
    let policies = LockPolicy.allCases
    let layers = policies.map { Layer(name: $0.rawValue, kind: .character, lockPolicy: $0) }
    let project = RSSProject(name: "Locks", shots: [Shot(name: "SH010", layers: layers)])
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .final, outputDirectory: FileManager.default.temporaryDirectory)
    let modes = try RenderPlanCompiler().compile(request).layers.map(\.mode)
    #expect(modes == [.restoreOriginalPixels, .reuseApprovedLayer, .regenerateWithStructure, .regenerateWithIdentity, .regenerateWithStyle, .regenerateFreely])
}

@Test func renderPlanCarriesMaskAndDepthControls() throws {
    let mask = AssetReference(name: "Mask", relativePath: "Assets/mask.png")
    let depth = AssetReference(name: "Depth", relativePath: "Assets/depth.png")
    let layer = Layer(name: "Actor", kind: .character, mask: mask, depth: depth)
    let project = RSSProject(name: "Controls", shots: [Shot(name: "SH010", layers: [layer])])
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .final, outputDirectory: FileManager.default.temporaryDirectory)
    let instruction = try RenderPlanCompiler().compile(request).layers[0]
    #expect(instruction.mask == mask)
    #expect(instruction.depth == depth)
    #expect(instruction.kind == .character)
    #expect(instruction.opacity == 1)
}

@Test func takeRoundTripPreservesExactRenderPlanSnapshot() throws {
    let project = RSSProject.starter
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .final, outputDirectory: FileManager.default.temporaryDirectory)
    let plan = try RenderPlanCompiler().compile(request)
    let take = Take(number: 1, rendererID: "local.metal-compositor", status: .completed, renderPlan: plan)
    let decoded = try JSONDecoder.rss.decode(Take.self, from: JSONEncoder.rss.encode(take))
    #expect(decoded.renderPlan == plan)
    #expect(decoded.renderPlan?.layers.map(\.mode) == [.regenerateWithIdentity, .restoreOriginalPixels])
}

@Test func takePersistsPartialRetakeRange() throws {
    let take = Take(number: 2, rendererID: "local.ltx-2.5-mlx", parentTakeID: UUID(), patchedRange: FrameRange(start: 24, end: 71), patchContinuity: PatchContinuityReport(entryChange: 0.02, exitChange: 0.03), identityReport: VisualIdentityReport(sampledFrames: 5, averageReferenceDistance: 2, maximumTemporalDistance: 3))
    let decoded = try JSONDecoder.rss.decode(Take.self, from: JSONEncoder.rss.encode(take))
    #expect(decoded.patchedRange == FrameRange(start: 24, end: 71))
    #expect(decoded.patchContinuity?.hasVisibleSeam == false)
    #expect(decoded.identityReport?.sampledFrames == 5)
}

@Test func frozenRenderPlanReconstructsEquivalentRetakeRequest() throws {
    var project = RSSProject.starter
    project.shots[0].layers[0].opacity = 0.42
    project.shots[0].tracks = [Track(name: "Camera", target: .camera, keyframes: [Keyframe(frame: 0, values: ["zoom": 1.2])])]
    let original = RenderRequest(project: project, shotID: project.shots[0].id, quality: .final, outputDirectory: FileManager.default.temporaryDirectory)
    let plan = try RenderPlanCompiler().compile(original)
    let retake = RenderRequest(plan: plan, rendererID: "local.metal-compositor", outputDirectory: FileManager.default.temporaryDirectory)
    #expect(try RenderPlanCompiler().compile(retake) == plan)
    #expect(retake.project.shots[0].preferredRendererID == "local.metal-compositor")
}

@Test func projectPackageCarriesAssetsAndReadsLegacyJSON() throws {
    var project = RSSProject.starter
    let reference = AssetReference(name: "Reference", relativePath: "Assets/reference.png")
    project.shots[0].layers[0].source = reference
    let mask = AssetReference(name: "Mask", relativePath: "Assets/mask.png")
    project.shots[0].layers[0].mask = mask
    project.shots[0].layers[0].depth = AssetReference(name: "Depth", relativePath: "Assets/depth.png")
    project.shots[0].layers[0].maskPoints = [MaskPoint(x: 0.5, y: 0.5, label: .foreground)]
    let archive = ProjectArchive(project: project, assets: ["reference.png": Data([1, 2, 3]), "mask.png": Data([4, 5, 6]), "depth.png": Data([7, 8, 9])])
    let decoded = try ProjectArchive(fileWrapper: archive.fileWrapper())
    #expect(decoded.project == project)
    #expect(decoded.assets["reference.png"] == Data([1, 2, 3]))
    #expect(decoded.project.shots[0].layers[0].depth?.name == "Depth")
    #expect(decoded.project.shots[0].layers[0].maskPoints.count == 1)

    let legacyProject = RSSProject.starter
    let legacy = FileWrapper(regularFileWithContents: try ProjectStore().encode(legacyProject))
    #expect(try ProjectArchive(fileWrapper: legacy).project == legacyProject)
}

@Test func projectPackageRejectsMissingAssets() {
    var project = RSSProject.starter
    project.shots[0].layers[0].source = AssetReference(name: "Missing", relativePath: "Assets/missing.png")
    #expect(throws: ProjectStoreError.self) {
        try ProjectArchive(project: project).fileWrapper()
    }
}

@Test func projectPackageOmitsUnreferencedAssetsButKeepsSharedOnes() throws {
    let shared = AssetReference(name: "Shared", relativePath: "Assets/shared.png")
    let first = Shot(name: "SH010", layers: [Layer(name: "A", kind: .character, source: shared)])
    let second = Shot(name: "SH020", layers: [Layer(name: "B", kind: .character, source: shared)])
    let archive = ProjectArchive(project: RSSProject(name: "Assets", shots: [first, second]), assets: ["shared.png": Data([1]), "orphan.png": Data([2])])
    let decoded = try ProjectArchive(fileWrapper: archive.fileWrapper())
    #expect(decoded.assets["shared.png"] == Data([1]))
    #expect(decoded.assets["orphan.png"] == nil)
}

@Test func projectPackageRetainsAssetsReferencedOnlyByTakeSnapshot() throws {
    let source = AssetReference(name: "Historical", relativePath: "Assets/history.png")
    let renderedProject = RSSProject(name: "Then", shots: [Shot(name: "SH010", layers: [Layer(name: "Old", kind: .character, source: source)])])
    let request = RenderRequest(project: renderedProject, shotID: renderedProject.shots[0].id, quality: .final, outputDirectory: FileManager.default.temporaryDirectory)
    let plan = try RenderPlanCompiler().compile(request)
    let take = Take(number: 1, rendererID: "test", status: .completed, renderPlan: plan)
    var current = renderedProject
    current.name = "Now"
    current.shots[0].layers = []
    current.shots[0].takes = [take]
    let archive = ProjectArchive(project: current, assets: ["history.png": Data([1, 2, 3])])
    let decoded = try ProjectArchive(fileWrapper: archive.fileWrapper())
    #expect(decoded.assets["history.png"] == Data([1, 2, 3]))
}

@Test func metalCompositorProducesPlayableMovie() async throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let image = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
    let png = CIContext().pngRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace)!
    let reference = AssetReference(name: "Red", relativePath: "Assets/red.png")
    let layer = Layer(name: "Red", kind: .background, source: reference, lockPolicy: .hardPixel)
    let project = RSSProject(name: "Composite", canvas: Canvas(width: 64, height: 64), frameRate: FrameRate(1), shots: [Shot(name: "SH010", frameCount: 2, layers: [layer])])
    let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: output, assets: ["red.png": png])
    let result = try await MetalCompositorRenderer().render(request)
    let attributes = try FileManager.default.attributesOfItem(atPath: result.outputURL.path)
    #expect((attributes[.size] as? Int ?? 0) > 0)
    let duration = try await AVURLAsset(url: result.outputURL).load(.duration)
    #expect(abs(duration.seconds - 2) < 0.01)
    let report = try await VideoQualityAnalyzer().analyze(result.outputURL)
    #expect(!report.hasVisibleMotion)
    #expect(report.stillFrameRatio == 1)

    let extracted = try await VideoRangePatcher().framePNG(from: result.outputURL, atFrame: 1, frameRate: FrameRate(1))
    #expect(!extracted.isEmpty)

    let blueImage = CIImage(color: .blue).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
    let bluePNG = CIContext().pngRepresentation(of: blueImage, format: .RGBA8, colorSpace: colorSpace)!
    let blueReference = AssetReference(name: "Blue", relativePath: "Assets/blue.png")
    let replacementShot = Shot(name: "Patch", frameCount: 1, layers: [Layer(name: "Blue", kind: .background, source: blueReference)])
    let replacementProject = RSSProject(name: "Patch", canvas: Canvas(width: 64, height: 64), frameRate: FrameRate(1), shots: [replacementShot])
    let replacement = try await MetalCompositorRenderer().render(RenderRequest(project: replacementProject, shotID: replacementShot.id, quality: .preview, outputDirectory: output.appending(path: "replacement"), assets: ["blue.png": bluePNG]))
    let patched = output.appending(path: "patched.mov")
    try await VideoRangePatcher().replacing(FrameRange(start: 1, end: 1), in: result.outputURL, with: replacement.outputURL, frameRate: FrameRate(1), outputURL: patched)
    let patchedDuration = try await AVURLAsset(url: patched).load(.duration)
    #expect(abs(patchedDuration.seconds - 2) < 0.05)
    let continuity = try await VideoRangePatcher().continuity(in: patched, around: FrameRange(start: 1, end: 1), frameRate: FrameRate(1), totalFrames: 2)
    #expect(continuity.hasVisibleSeam)
}

@Test func metalCompositorMixesShotAudioIntoTake() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let audioURL = root.appending(path: "tone.caf")
    let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    let file = try AVAudioFile(forWriting: audioURL, settings: format.settings)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)!
    buffer.frameLength = 44_100
    try file.write(from: buffer)
    let audio = AssetReference(name: "Tone", relativePath: "Assets/tone.caf")
    let clip = AudioClip(name: "Tone", source: audio, startFrame: 0, frameCount: 2)
    let image = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
    let png = CIContext().pngRepresentation(of: image, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
    let source = AssetReference(name: "Black", relativePath: "Assets/black.png")
    let shot = Shot(name: "SH010", frameCount: 2, layers: [Layer(name: "BG", kind: .background, source: source)], audioClips: [clip])
    let project = RSSProject(name: "Audio", canvas: Canvas(width: 64, height: 64), frameRate: FrameRate(1), shots: [shot])
    let request = RenderRequest(project: project, shotID: shot.id, quality: .preview, outputDirectory: root, assets: ["black.png": png, "tone.caf": try Data(contentsOf: audioURL)])
    let result = try await MetalCompositorRenderer().render(request)
    #expect(try await AVURLAsset(url: result.outputURL).loadTracks(withMediaType: .audio).count == 1)
}

@Test func sequenceExporterConcatenatesPromotedTakesInShotOrder() async throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let image = CIImage(color: .blue).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
    let png = CIContext().pngRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace)!
    let reference = AssetReference(name: "Blue", relativePath: "Assets/blue.png")
    let outputRoot = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var rendered: [Shot] = []
    for number in 1...2 {
        var shot = Shot(name: "SH0\(number)0", frameCount: 2, layers: [Layer(name: "Blue", kind: .background, source: reference)])
        let project = RSSProject(name: "Part", canvas: Canvas(width: 64, height: 64), frameRate: FrameRate(1), shots: [shot])
        let result = try await MetalCompositorRenderer().render(RenderRequest(project: project, shotID: shot.id, quality: .preview, outputDirectory: outputRoot, assets: ["blue.png": png]))
        shot.takes = [Take(number: 1, rendererID: result.rendererID, status: .completed, outputRelativePath: result.outputURL.path, isPromoted: true)]
        rendered.append(shot)
    }
    let sequence = outputRoot.appending(path: "sequence.mov")
    try await SequenceExporter().export(RSSProject(name: "Sequence", canvas: Canvas(width: 64, height: 64), frameRate: FrameRate(1), shots: rendered), to: sequence)
    let duration = try await AVURLAsset(url: sequence).load(.duration)
    #expect(abs(duration.seconds - 4) < 0.01)
}

@Test func sequenceExporterRequiresPromotedTakeForEveryShot() async {
    await #expect(throws: SequenceExportError.self) {
        try await SequenceExporter().export(RSSProject.starter, to: FileManager.default.temporaryDirectory.appending(path: "missing.mov"))
    }
}

@Test func metalCompositorAppliesLayerMaskWithoutChangingSource() throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let bounds = CGRect(x: 0, y: 0, width: 64, height: 64)
    let sourceImage = CIImage(color: .red).cropped(to: bounds)
    let sourceData = CIContext().pngRepresentation(of: sourceImage, format: .RGBA8, colorSpace: colorSpace)!
    let left = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 64))
    let maskImage = left.composited(over: CIImage(color: .black).cropped(to: bounds))
    let maskData = CIContext().pngRepresentation(of: maskImage, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())!
    let source = AssetReference(name: "Red", relativePath: "Assets/red.png")
    let mask = AssetReference(name: "Half", relativePath: "Assets/mask.png")
    let layer = Layer(name: "Masked", kind: .character, source: source, lockPolicy: .layer, mask: mask)
    let project = RSSProject(name: "Mask", canvas: Canvas(width: 64, height: 64), shots: [Shot(name: "SH010", layers: [layer])])
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory, assets: ["red.png": sourceData, "mask.png": maskData])

    let frame = try MetalCompositorRenderer.compositeFrame(request, frameNumber: 0)
    let bitmap = CIContext().createCGImage(frame, from: bounds)!
    let pixels = NSBitmapImageRep(cgImage: bitmap)
    #expect((pixels.colorAt(x: 16, y: 32)?.redComponent ?? 0) > 0.8)
    #expect((pixels.colorAt(x: 48, y: 32)?.redComponent ?? 1) < 0.2)
    #expect(sourceData == CIContext().pngRepresentation(of: sourceImage, format: .RGBA8, colorSpace: colorSpace))
}

@Test func metalCompositorAppliesCameraPanToWholeScene() throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let sourceImage = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 64))
    let sourceData = CIContext().pngRepresentation(of: sourceImage, format: .RGBA8, colorSpace: colorSpace)!
    let source = AssetReference(name: "Red", relativePath: "Assets/red.png")
    let layer = Layer(name: "Red", kind: .character, source: source)
    let camera = Track(name: "Camera", target: .camera, keyframes: [Keyframe(frame: 0, values: ["x": 20, "y": 0, "zoom": 1, "rotation": 0])])
    let project = RSSProject(name: "Camera", canvas: Canvas(width: 64, height: 64), shots: [Shot(name: "SH010", layers: [layer], tracks: [camera])])
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory, assets: ["red.png": sourceData])
    let frame = try MetalCompositorRenderer.compositeFrame(request, frameNumber: 0)
    let bitmap = NSBitmapImageRep(cgImage: CIContext().createCGImage(frame, from: CGRect(x: 0, y: 0, width: 64, height: 64))!)
    #expect((bitmap.colorAt(x: 4, y: 32)?.redComponent ?? 0) > 0.8)
    #expect((bitmap.colorAt(x: 60, y: 32)?.redComponent ?? 1) < 0.2)
}

@Test func cameraTracksAndInteractionConstraintsValidate() throws {
    let actor = Layer(name: "Actor", kind: .character)
    let cup = Layer(name: "Cup", kind: .prop)
    let camera = Track(name: "Camera", target: .camera, keyframes: [Keyframe(frame: 0, values: ["fov": 35])])
    let contact = InteractionConstraint(subjectLayerID: actor.id, subjectAnchor: "leftHand", objectLayerID: cup.id, objectAnchor: "handle", startFrame: 12, endFrame: 36)
    let project = RSSProject(name: "Interaction", shots: [Shot(name: "SH010", layers: [actor, cup], tracks: [camera], constraints: [contact])])
    try project.validate()
}

@Test func promotingTakeKeepsExactlyOneCompletedSelection() {
    let first = Take(number: 1, rendererID: "a", status: .completed, isPromoted: true)
    let second = Take(number: 2, rendererID: "b", status: .completed)
    let failed = Take(number: 3, rendererID: "c", status: .failed)
    var shot = Shot(name: "SH010", takes: [first, second, failed])
    shot.promoteTake(second.id)
    #expect(shot.takes.map(\.isPromoted) == [false, true, false])
    shot.promoteTake(failed.id)
    #expect(shot.takes.map(\.isPromoted) == [false, true, false])
}

@Test func takeMigrationDefaultsPromotionAndProjectRejectsTwoPromotedTakes() throws {
    let take = Take(number: 1, rendererID: "legacy", status: .completed)
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder.rss.encode(take)) as? [String: Any])
    object.removeValue(forKey: "isPromoted")
    let migrated = try JSONDecoder.rss.decode(Take.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(!migrated.isPromoted)
    #expect(migrated.parentTakeID == nil)

    let first = Take(number: 1, rendererID: "a", status: .completed, isPromoted: true)
    let second = Take(number: 2, rendererID: "b", status: .completed, isPromoted: true)
    let project = RSSProject(name: "Invalid", shots: [Shot(name: "SH010", takes: [first, second])])
    #expect(throws: ProjectValidationError.self) { try project.validate() }
}

@Test func retakeLineageSurvivesPersistence() throws {
    let parent = Take(number: 1, rendererID: "test", status: .completed)
    let child = Take(number: 2, rendererID: "test", status: .completed, parentTakeID: parent.id)
    let decoded = try JSONDecoder.rss.decode(Take.self, from: JSONEncoder.rss.encode(child))
    #expect(decoded.parentTakeID == parent.id)
}

@Test func xSheetHoldsDrawingAndRejectsOverlap() throws {
    let layer = Layer(name: "Face", kind: .character)
    let first = AssetReference(name: "A", relativePath: "Assets/a.png")
    let second = AssetReference(name: "B", relativePath: "Assets/b.png")
    var shot = Shot(name: "SH010", layers: [layer], xSheet: XSheet(exposures: [
        Exposure(layerID: layer.id, startFrame: 0, frameCount: 2, drawing: first),
        Exposure(layerID: layer.id, startFrame: 2, frameCount: 2, drawing: second)
    ]))
    #expect(shot.xSheet.drawing(for: layer.id, at: 1) == first)
    #expect(shot.xSheet.drawing(for: layer.id, at: 2) == second)
    shot.xSheet.exposures[1].startFrame = 1
    let project = RSSProject(name: "Overlap", shots: [shot])
    #expect(throws: ProjectValidationError.self) { try project.validate() }
}

@Test func xSheetSetExposureReplacesOnlyOverlappingCells() {
    let layerID = UUID()
    let otherID = UUID()
    var sheet = XSheet(exposures: [
        Exposure(layerID: layerID, startFrame: 0, frameCount: 2),
        Exposure(layerID: layerID, startFrame: 4, frameCount: 2),
        Exposure(layerID: otherID, startFrame: 1, frameCount: 4)
    ])
    sheet.setExposure(layerID: layerID, startFrame: 1, frameCount: 3, drawing: nil)
    #expect(sheet.exposures.filter { $0.layerID == layerID }.map(\.startFrame).sorted() == [1, 4])
    #expect(sheet.exposures.contains { $0.layerID == otherID })
    let inserted = sheet.exposures.first { $0.layerID == layerID && $0.startFrame == 1 }!
    sheet.removeExposure(inserted.id)
    #expect(!sheet.exposures.contains { $0.id == inserted.id })
}

@Test func duplicatingShotRemapsProductionRelationshipsAndDropsTakes() throws {
    let actor = Layer(name: "Actor", kind: .character)
    let prop = Layer(name: "Prop", kind: .prop)
    let track = Track(name: "Actor Move", layerID: actor.id, keyframes: [Keyframe(frame: 0, values: ["x": 1])])
    let exposure = Exposure(layerID: actor.id, startFrame: 0, drawing: AssetReference(name: "A", relativePath: "Assets/a.png"))
    let constraint = InteractionConstraint(subjectLayerID: actor.id, subjectAnchor: "hand", objectLayerID: prop.id, objectAnchor: "handle", startFrame: 0, endFrame: 10)
    let shot = Shot(name: "SH010", layers: [actor, prop], tracks: [track], xSheet: XSheet(exposures: [exposure]), constraints: [constraint], takes: [Take(number: 1, rendererID: "test", status: .completed)])
    let copy = shot.duplicated(name: "SH020")
    #expect(copy.id != shot.id)
    #expect(Set(copy.layers.map(\.id)).isDisjoint(with: shot.layers.map(\.id)))
    #expect(copy.takes.isEmpty)
    guard case .layer(let trackedID) = copy.tracks[0].target else { Issue.record("Expected layer track"); return }
    #expect(trackedID == copy.layers[0].id)
    #expect(copy.xSheet.exposures[0].layerID == copy.layers[0].id)
    #expect(copy.constraints[0].subjectLayerID == copy.layers[0].id)
    #expect(copy.constraints[0].objectLayerID == copy.layers[1].id)
    try RSSProject(name: "Copy", shots: [copy]).validate()
}

@Test func layerDuplicationAndRemovalMaintainTracksAndXSheet() throws {
    let layer = Layer(name: "Actor", kind: .character)
    let other = Layer(name: "Prop", kind: .prop)
    let track = Track(name: "Move", layerID: layer.id, keyframes: [Keyframe(frame: 0, values: ["x": 10])])
    let exposure = Exposure(layerID: layer.id, startFrame: 0)
    let constraint = InteractionConstraint(subjectLayerID: layer.id, subjectAnchor: "hand", objectLayerID: other.id, objectAnchor: "handle", startFrame: 0, endFrame: 10)
    var shot = Shot(name: "SH010", layers: [layer, other], tracks: [track], xSheet: XSheet(exposures: [exposure]), constraints: [constraint])
    guard let copyID = shot.duplicateLayer(layer.id) else { Issue.record("Expected duplicated layer"); return }
    #expect(shot.layers.first(where: { $0.id == copyID })?.name == "Actor Copy")
    #expect(shot.tracks.contains { $0.target == .layer(copyID) })
    #expect(shot.xSheet.exposures.contains { $0.layerID == copyID })
    shot.removeLayer(layer.id)
    #expect(!shot.tracks.contains { $0.target == .layer(layer.id) })
    #expect(!shot.xSheet.exposures.contains { $0.layerID == layer.id })
    #expect(shot.constraints.isEmpty)
    try RSSProject(name: "Layers", shots: [shot]).validate()
}

@Test func shrinkingShotTrimsFrameBoundProductionData() throws {
    let actor = Layer(name: "Actor", kind: .character)
    let prop = Layer(name: "Prop", kind: .prop)
    let track = Track(name: "Move", layerID: actor.id, keyframes: [
        Keyframe(frame: 20, values: ["x": 1]), Keyframe(frame: 70, values: ["x": 2])
    ])
    let exposure = Exposure(layerID: actor.id, startFrame: 40, frameCount: 20)
    let removedExposure = Exposure(layerID: actor.id, startFrame: 70, frameCount: 2)
    let constraint = InteractionConstraint(subjectLayerID: actor.id, subjectAnchor: "hand", objectLayerID: prop.id, objectAnchor: "handle", startFrame: 20, endFrame: 70)
    var shot = Shot(name: "SH010", frameCount: 80, layers: [actor, prop], tracks: [track], xSheet: XSheet(exposures: [exposure, removedExposure]), constraints: [constraint])
    shot.resize(to: 48)
    #expect(shot.tracks[0].keyframes.map(\.frame) == [20])
    #expect(shot.xSheet.exposures.count == 1)
    #expect(shot.xSheet.exposures[0].frameCount == 8)
    #expect(shot.constraints[0].endFrame == 47)
    try RSSProject(name: "Resize", shots: [shot]).validate()
}

@Test func audioClipsPersistDuplicateAndTrimWithShot() throws {
    let source = AssetReference(name: "Dialogue", relativePath: "Assets/dialogue.wav")
    let clip = AudioClip(name: "Line 1", source: source, startFrame: 20, frameCount: 40, gain: 0.8)
    var shot = Shot(name: "SH010", frameCount: 80, audioClips: [clip])
    let copy = shot.duplicated()
    #expect(copy.audioClips.count == 1)
    #expect(copy.audioClips[0].id != clip.id)
    #expect(copy.audioClips[0].source == source)
    shot.resize(to: 48)
    #expect(shot.audioClips[0].frameCount == 28)
    let project = RSSProject(name: "Audio", shots: [shot])
    try project.validate()
    #expect(try ProjectStore().decode(ProjectStore().encode(project)).shots[0].audioClips == shot.audioClips)
}

@Test func dialogueCueValidatesReferencesAndTrimsVisemes() throws {
    let character = CharacterBible(name: "Mina")
    let source = AssetReference(name: "Line", relativePath: "Assets/line.wav")
    let audio = AudioClip(name: "Line", source: source, startFrame: 0, frameCount: 48)
    let cue = DialogueCue(characterID: character.id, text: "Hello", startFrame: 10, endFrame: 60, audioClipID: audio.id, visemes: [VisemeCue(frame: 12, shape: "A"), VisemeCue(frame: 55, shape: "O")])
    var shot = Shot(name: "SH010", frameCount: 72, audioClips: [audio], dialogueCues: [cue])
    shot.resize(to: 48)
    #expect(shot.dialogueCues[0].endFrame == 47)
    #expect(shot.dialogueCues[0].visemes.map(\.shape) == ["A"])
    try RSSProject(name: "Dialogue", characters: [character], shots: [shot]).validate()

    shot.dialogueCues[0].audioClipID = UUID()
    #expect(throws: ProjectValidationError.self) { try RSSProject(name: "Invalid", characters: [character], shots: [shot]).validate() }
}

@Test func textVisemesStayInsideDialogueTiming() async throws {
    let cue = DialogueCue(text: "아이오", startFrame: 10, endFrame: 20)
    let visemes = try await TextVisemeProcessor().visemes(for: cue)
    #expect(visemes.map(\.shape) == ["A", "I", "O"])
    #expect(visemes.allSatisfy { (10...20).contains($0.frame) })
}

@Test func subtitleExporterOffsetsDialogueAcrossShots() {
    let actor = CharacterBible(name: "Mina")
    var first = Shot(name: "A", frameCount: 24)
    first.dialogueCues = [DialogueCue(characterID: actor.id, text: "Hello", startFrame: 0, endFrame: 11)]
    var second = Shot(name: "B", frameCount: 24)
    second.dialogueCues = [DialogueCue(text: "World", startFrame: 12, endFrame: 23)]
    let project = RSSProject(name: "Subs", frameRate: FrameRate(24), characters: [actor], shots: [first, second])

    let srt = SubtitleExporter().contents(for: project)
    #expect(srt.contains("00:00:00,000 --> 00:00:00,500\nMina: Hello"))
    #expect(srt.contains("00:00:01,500 --> 00:00:02,000\nWorld"))
}

@Test func productionCheckerFindsActionableShotProblems() {
    var shot = Shot(name: "SH010")
    shot.layers = [Layer(name: "Pending", kind: .character, approval: .generated)]
    shot.dialogueCues = [DialogueCue(text: "Hello", startFrame: 0, endFrame: 12)]

    let issues = ProductionChecker().check(RSSProject(name: "Check", shots: [shot]))
    #expect(issues.contains { $0.id.contains("promoted-take") })
    #expect(issues.contains { $0.message.contains("has no image") })
    #expect(issues.contains { $0.message.contains("needs approval") })
    #expect(issues.contains { $0.message.contains("has no visemes") })
}

@Test func qwenRuntimeDetectsDownloadedSnapshot() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let executable = root.appending(path: "mlxgen")
    let snapshot = root.appending(path: "cache/models--AbstractFramework--qwen-image-edit-2511-4bit/snapshots/revision")
    try FileManager.default.createDirectory(at: snapshot, withIntermediateDirectories: true)
    try Data().write(to: executable)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    try Data("{}".utf8).write(to: snapshot.appending(path: "model_index.json"))
    defer { try? FileManager.default.removeItem(at: root) }

    let runtime = QwenImageEditRuntime(executableURL: executable, cacheURL: root.appending(path: "cache"))
    #expect(runtime.isReady)
    #expect(!QwenImageEditRuntime(executableURL: executable, cacheURL: root.appending(path: "cache"), model: QwenImageEditRuntime.highFidelityModel).isModelReady)
    let blobs = root.appending(path: "cache/models--AbstractFramework--qwen-image-edit-2511-4bit/blobs")
    try FileManager.default.createDirectory(at: blobs, withIntermediateDirectories: true)
    try Data().write(to: blobs.appending(path: "weights.incomplete"))
    #expect(!runtime.isModelReady)
}

@Test func qwenRuntimeDetectsComponentBasedSnapshotWithoutModelIndex() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let snapshot = root.appending(path: "cache/models--AbstractFramework--qwen-image-edit-2511-4bit/snapshots/revision")
    let executable = root.appending(path: "mlxgen")
    try FileManager.default.createDirectory(at: snapshot, withIntermediateDirectories: true)
    for path in [
        "text_encoder/model.safetensors.index.json",
        "transformer/model.safetensors.index.json",
        "vae/model.safetensors.index.json",
        "tokenizer/tokenizer.json"
    ] {
        let file = snapshot.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: file)
    }
    FileManager.default.createFile(atPath: executable.path, contents: Data())
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

    let runtime = QwenImageEditRuntime(executableURL: executable, cacheURL: root.appending(path: "cache"))
    #expect(runtime.isReady)
}

@Test func qwenProcessorRunsExternalMLXContract() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let executable = root.appending(path: "fake-mlxgen")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let script = """
    #!/bin/sh
    input=""
    output=""
    count=0
    has_negative=0
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --image) count=$((count + 1)); [ -z "$input" ] && input="$2"; shift 2 ;;
        --output) output="$2"; shift 2 ;;
        --negative) has_negative=1; shift 2 ;;
        *) shift ;;
      esac
    done
    [ "$count" -eq 2 ] || exit 9
    [ "$has_negative" -eq 1 ] || exit 10
    cp "$input" "$output"
    """
    try Data(script.utf8).write(to: executable)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = CIContext().pngRepresentation(of: CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64)), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())!
    let request = ImageEditRequest(sourceData: source, referenceData: [Data("reference".utf8)], prompt: "change expression", negativePrompt: "generic rendering", width: 64, height: 64, outputDirectory: root.appending(path: "job"))

    let result = try await QwenImageEditMLXProcessor(executableURL: executable).edit(request)
    #expect(NSBitmapImageRep(data: result.imageData)?.pixelsWide == 64)
}

@Test func qwenProcessorPreparesPortraitInputAtRequestedShotRatio() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let executable = root.appending(path: "fake-mlxgen")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let script = """
    #!/bin/sh
    input=""
    output=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --image) [ -z "$input" ] && input="$2"; shift 2 ;;
        --output) output="$2"; shift 2 ;;
        *) shift ;;
      esac
    done
    cp "$input" "$output"
    """
    try Data(script.utf8).write(to: executable)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    defer { try? FileManager.default.removeItem(at: root) }

    let portrait = NSImage(size: NSSize(width: 100, height: 300))
    portrait.lockFocus()
    NSColor.systemBlue.setFill()
    NSRect(x: 0, y: 0, width: 100, height: 300).fill()
    portrait.unlockFocus()
    let bitmap = NSBitmapImageRep(data: portrait.tiffRepresentation!)!
    let source = bitmap.representation(using: .png, properties: [:])!
    let request = ImageEditRequest(sourceData: source, prompt: "place in a classroom", width: 160, height: 90, outputDirectory: root.appending(path: "job"))

    let result = try await QwenImageEditMLXProcessor(executableURL: executable).edit(request)
    let prepared = try #require(NSBitmapImageRep(data: result.imageData))
    #expect(prepared.pixelsWide == 160)
    #expect(prepared.pixelsHigh == 90)
}

@Test func imageEditRecipeSurvivesLayerPersistence() throws {
    let reference = AssetReference(name: "Front", relativePath: "Assets/front.png")
    let recipe = ImageEditRecipe(processorID: "qwen", model: "2511", prompt: "smile", steps: 12, guidance: 4, seed: 42, reference: reference)
    let layer = Layer(name: "Edit", kind: .character, imageEditRecipe: recipe)
    let restored = try JSONDecoder.rss.decode(Layer.self, from: JSONEncoder.rss.encode(layer))
    #expect(restored.imageEditRecipe == recipe)
}

@Test func projectPackageRetainsImageEditRecipeReference() throws {
    let reference = AssetReference(name: "Identity", relativePath: "Assets/identity.png")
    let second = AssetReference(name: "Second", relativePath: "Assets/second.png")
    var recipe = ImageEditRecipe(processorID: "qwen", model: "2511", prompt: "smile", steps: 12, guidance: 4, seed: 1, reference: reference)
    recipe.secondaryReference = second
    var shot = Shot(name: "Recipe")
    shot.layers = [Layer(name: "Edit", kind: .character, imageEditRecipe: recipe)]
    let archive = ProjectArchive(project: RSSProject(name: "Recipe", shots: [shot]), assets: ["identity.png": Data("identity".utf8), "second.png": Data("second".utf8)])
    let restored = try ProjectArchive(fileWrapper: archive.fileWrapper())
    #expect(restored.assets["identity.png"] == Data("identity".utf8))
    #expect(restored.assets["second.png"] == Data("second".utf8))
}

@Test func ltxRendererRunsImageToVideoContract() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let model = root.appending(path: "model")
    try FileManager.default.createDirectory(at: model, withIntermediateDirectories: true)
    try Data().write(to: model.appending(path: "transformer-distilled.safetensors"))
    try Data().write(to: model.appending(path: "spatial_upscaler_x2_v1_1.safetensors"))
    let gemma = root.appending(path: "gemma")
    try FileManager.default.createDirectory(at: gemma, withIntermediateDirectories: true)
    func executable(_ name: String, _ script: String) throws -> URL {
        let url = root.appending(path: name)
        try Data(script.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }
    let ltx = try executable("ltx", "#!/bin/sh\nfor last; do :; done\nprintf raw > \"$last\"\n")
    let ffmpeg = try executable("ffmpeg", "#!/bin/sh\nfor last; do :; done\nprintf movie > \"$last\"\n")
    defer { try? FileManager.default.removeItem(at: root) }
    let source = AssetReference(name: "Frame", relativePath: "Assets/frame.png")
    var shot = Shot(name: "I2V", layers: [Layer(name: "Frame", kind: .character, source: source)])
    shot.motionPrompt = "blink gently"
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 10, pixelsHigh: 30, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.setColor(.red, atX: 5, y: 15)
    let imageData = bitmap.representation(using: .png, properties: [:])!
    let request = RenderRequest(project: RSSProject(name: "LTX", shots: [shot]), shotID: shot.id, quality: .preview, outputDirectory: root.appending(path: "output"), assets: ["frame.png": imageData])
    let renderer = LTXVideoRenderer(runtime: LTXVideoRuntime(executableURL: ltx, modelURL: model, ffmpegURL: ffmpeg, gemmaCacheURL: gemma))

    #expect(await renderer.canRender(request))
    let result = try await renderer.render(request)
    #expect(FileManager.default.fileExists(atPath: result.outputURL.path))
    let fittedURL = root.appending(path: "fitted.png")
    try LTXVideoRenderer.writeFittedPNG(imageData, to: fittedURL, width: 512, height: 320)
    let fitted = NSBitmapImageRep(data: try Data(contentsOf: fittedURL))
    #expect(fitted?.pixelsWide == 512)
    #expect(fitted?.pixelsHigh == 320)
    #expect(!FileManager.default.fileExists(atPath: result.outputURL.deletingLastPathComponent().appending(path: "generated.mp4").path))
}

@Test func ltxFinalRunsConfiguredVideoFinisher() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = root.appending(path: "model")
    let gemma = root.appending(path: "gemma")
    try FileManager.default.createDirectory(at: model, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: gemma, withIntermediateDirectories: true)
    try Data().write(to: model.appending(path: "transformer-distilled.safetensors"))
    try Data().write(to: model.appending(path: "spatial_upscaler_x2_v1_1.safetensors"))
    let executable = root.appending(path: "ltx")
    try Data("#!/bin/sh\nfor last; do :; done\nprintf raw > \"$last\"\n".utf8).write(to: executable)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

    let source = AssetReference(name: "Frame", relativePath: "Assets/frame.png")
    var shot = Shot(name: "Final", layers: [Layer(name: "Frame", kind: .character, source: source)])
    shot.motionPrompt = "blink once"
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 16, pixelsHigh: 9, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let image = bitmap.representation(using: .png, properties: [:])!
    let marker = root.appending(path: "finisher-ran")
    let request = RenderRequest(project: RSSProject(name: "Final", shots: [shot]), shotID: shot.id, quality: .final, outputDirectory: root.appending(path: "output"), assets: ["frame.png": image])
    let runtime = LTXVideoRuntime(executableURL: executable, modelURL: model, ffmpegURL: executable, gemmaCacheURL: gemma)
    let renderer = LTXVideoRenderer(runtime: runtime, finalFinisher: TestVideoFinisher(markerURL: marker))

    let result = try await renderer.render(request)

    #expect(result.finisherID == "test.finisher")
    #expect(FileManager.default.fileExists(atPath: marker.path))
    #expect(try Data(contentsOf: result.outputURL) == Data("finished".utf8))
}

@Test func ltxAutomaticallyProtectsTwoDimensionalStyleAndSilencesOutput() {
    var shot = Shot(name: "Anime", layers: [Layer(name: "Character", kind: .character, lockPolicy: .identity)])
    shot.motionPrompt = "blink once"
    let style = StyleBible(lineArt: StyleDimension(notes: "thin charcoal outlines"), coloring: StyleDimension(notes: "limited pastel palette"))
    let prompt = LTXVideoRenderer.composedPrompt(for: shot, style: style)

    #expect(prompt.contains("blink once"))
    #expect(prompt.contains("2D hand-drawn cel animation"))
    #expect(prompt.contains("exact character identity"))
    #expect(prompt.contains("thin charcoal outlines"))
    #expect(prompt.contains("limited pastel palette"))
    #expect(prompt.contains("Silent visual shot"))
    #expect(prompt.contains("Keep both feet fixed"))
    #expect(prompt.contains("one natural blink near the middle"))
    #expect(prompt.contains("without morphing"))

    shot.performanceBeats = [PerformanceBeat(frame: 12, kind: .gesture, instruction: "raises the right hand in a small wave")]
    let directed = LTXVideoRenderer.composedPrompt(for: shot, style: style)
    #expect(directed.contains("At about 26%"))
    #expect(directed.contains("raises the right hand"))
    #expect(!directed.contains("one natural blink near the middle"))

    shot.motionPrompt = "walk forward slowly"
    #expect(!LTXVideoRenderer.composedPrompt(for: shot, style: style).contains("Keep both feet fixed"))
    #expect(LTXVideoRenderer.steps(for: .fast) == (4, 2))
    #expect(LTXVideoRenderer.steps(for: .balanced) == (8, 3))
    #expect(LTXVideoRenderer.steps(for: .high) == (12, 5))
}

@Test func styleAnalyzerBuildsReusableLocalProfile() throws {
    let context = CIContext()
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let red = CIImage(color: CIColor(red: 0.9, green: 0.1, blue: 0.1)).cropped(to: CGRect(x: 0, y: 0, width: 80, height: 120))
    let blue = CIImage(color: CIColor(red: 0.1, green: 0.2, blue: 0.8)).cropped(to: CGRect(x: 0, y: 0, width: 160, height: 90))
    let data = [red, blue].compactMap { context.pngRepresentation(of: $0, format: .RGBA8, colorSpace: colorSpace) }

    let profile = try StyleAnalyzer().analyze(data, name: "Series Look")
    #expect(profile.name == "Series Look")
    #expect(profile.referenceCount == 2)
    #expect(!profile.palette.isEmpty)
    #expect(profile.averageSaturation > 0.5)
    #expect(profile.promptFragment.contains("Representative palette"))

    var style = StyleBible(profile: profile)
    let encoded = try JSONEncoder.rss.encode(style)
    style = try JSONDecoder.rss.decode(StyleBible.self, from: encoded)
    #expect(style.profile?.name == profile.name)
    #expect(style.profile?.palette == profile.palette)
    #expect(style.profile?.descriptors == profile.descriptors)
    #expect(style.profile?.referenceCount == profile.referenceCount)
}

@Test func onlyHumanApprovedReferencesBecomeIdentityAnchors() {
    let generated = BibleReference(asset: AssetReference(name: "Draft", relativePath: "Assets/draft.png"), role: .front)
    let approved = BibleReference(asset: AssetReference(name: "Approved", relativePath: "Assets/approved.png"), role: .threeQuarter, approval: .approved)
    let character = CharacterBible(name: "Mina", references: [generated, approved])
    #expect(character.approvedReferences == [approved.asset])
}

@Test func externalRendererReceivesPlanAndReturnsDeclaredOutput() async throws {
    let manifest = RendererPluginManifest(
        id: "test.copy",
        displayName: "Copy Renderer",
        executable: "/bin/cp",
        arguments: ["{plan}", "{output}/result.json"],
        outputFile: "result.json",
        capabilities: [.deterministicLayers]
    )
    let project = RSSProject.starter
    let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: output)
    let result = try await ExternalProcessRenderer(manifest: manifest, pluginDirectory: output).render(request)
    #expect(result.rendererID == "test.copy")
    #expect(FileManager.default.fileExists(atPath: result.outputURL.path))
}

@Test func trackSamplesHoldLinearAndEaseKeyframes() {
    let layerID = UUID()
    let linear = Track(name: "Move", layerID: layerID, keyframes: [
        Keyframe(frame: 0, values: ["x": 0]),
        Keyframe(frame: 10, values: ["x": 100])
    ])
    #expect(linear.values(at: 5)["x"] == 50)

    let hold = Track(name: "Hold", layerID: layerID, keyframes: [
        Keyframe(frame: 0, values: ["x": 0], interpolation: .hold),
        Keyframe(frame: 10, values: ["x": 100])
    ])
    #expect(hold.values(at: 5)["x"] == 0)
}

@Test func trackSetAndRemoveKeyframeKeepsUniqueSortedFrames() {
    let layerID = UUID()
    var track = Track(name: "Move", layerID: layerID, keyframes: [Keyframe(frame: 10, values: ["x": 1])])
    track.setKeyframe(Keyframe(frame: 0, values: ["x": 0], interpolation: .hold))
    track.setKeyframe(Keyframe(frame: 10, values: ["x": 2], interpolation: .linear))
    #expect(track.keyframes.map(\.frame) == [0, 10])
    #expect(track.keyframes[1].values["x"] == 2)
    track.removeKeyframe(at: 0)
    #expect(track.keyframes.map(\.frame) == [10])
}

@Test func shotKeyframeNavigationCombinesCameraAndSelectedLayer() {
    let selected = Layer(name: "A", kind: .character)
    let other = Layer(name: "B", kind: .prop)
    let shot = Shot(name: "SH010", layers: [selected, other], tracks: [
        Track(name: "A", layerID: selected.id, keyframes: [Keyframe(frame: 12, values: [:])]),
        Track(name: "B", layerID: other.id, keyframes: [Keyframe(frame: 18, values: [:])]),
        Track(name: "Camera", target: .camera, keyframes: [Keyframe(frame: 6, values: [:]), Keyframe(frame: 12, values: [:])])
    ])
    #expect(shot.keyframeFrames(for: selected.id) == [6, 12])
    #expect(shot.keyframeFrames(for: other.id) == [6, 12, 18])
}

@Test func maskPointsAreNormalizedAndProcessorRequiresAPrompt() async {
    let point = MaskPoint(x: 2, y: -1, label: .foreground)
    #expect(point.x == 1)
    #expect(point.y == 0)
    let processor = SAM21MLXProcessor(pythonURL: URL(filePath: "/missing"), workerURL: URL(filePath: "/missing"), sourceRoot: URL(filePath: "/missing"), weightsURL: URL(filePath: "/missing"))
    let request = AssetProcessRequest(source: AssetReference(name: "A", relativePath: "Assets/a.png"), sourceData: Data(), points: [], outputDirectory: FileManager.default.temporaryDirectory)
    await #expect(throws: AssetProcessingError.self) { try await processor.process(request) }
}

@Test func samRuntimeUsesInstalledBackendAndEnvironmentOverrides() throws {
    let support = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let root = support.appending(path: "RSS Studio/Backends/SAM21MLX")
    let python = root.appending(path: ".venv/bin/python")
    let paths = [python, root.appending(path: "worker.py"), root.appending(path: "sam2.1_mlx/src/placeholder"), root.appending(path: "weights/sam2.1_hiera_small.safetensors")]
    for path in paths {
        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: path)
    }
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: python.path)

    let installed = SAM21Runtime.resolve(environment: [:], applicationSupport: support)
    #expect(installed.isReady)

    let override = support.appending(path: "custom.weights")
    let overridden = SAM21Runtime.resolve(environment: ["RSS_SAM21_WEIGHTS": override.path], applicationSupport: support)
    #expect(overridden.weightsURL == override)
    #expect(overridden.missingComponents == ["SAM 2.1 Small weights"])
}

@Test func depthRuntimeFindsDevelopmentModelAndHonorsOverride() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let model = root.appending(path: "work/models/depth-anything-v2-small/DepthAnythingV2SmallF16.mlpackage")
    try FileManager.default.createDirectory(at: model, withIntermediateDirectories: true)
    let runtime = DepthAnythingRuntime.resolve(environment: [:], applicationSupport: root.appending(path: "empty"), developmentRoot: root)
    #expect(runtime.isReady)
    #expect(runtime.modelURL == model)

    let override = root.appending(path: "override.mlpackage")
    #expect(DepthAnythingRuntime.resolve(environment: ["RSS_DEPTH_ANYTHING_MODEL": override.path], applicationSupport: root).modelURL == override)
}

@Test func downloadedDepthAnythingModelProducesDepthPNG() async throws {
    let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let runtime = DepthAnythingRuntime.resolve(applicationSupport: root.appending(path: "work/empty-support"), developmentRoot: root)
    guard runtime.isReady else { return }
    let bounds = CGRect(x: 0, y: 0, width: 128, height: 96)
    let source = CIImage(color: .cyan).cropped(to: bounds)
    let sourceData = CIContext().pngRepresentation(of: source, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
    let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let request = DepthProcessRequest(source: AssetReference(name: "Input", relativePath: "Assets/input.png"), sourceData: sourceData, outputDirectory: output)
    let result = try await runtime.processor().processDepth(request)
    #expect(CIImage(data: result.depthMapData) != nil)
    #expect(result.depthMapData.count > 1_000)
}

@Test func maskBrushAddsAndErasesPixels() throws {
    let colorSpace = CGColorSpaceCreateDeviceGray()
    let blank = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 32))
    let png = CIContext().pngRepresentation(of: blank, format: .L8, colorSpace: colorSpace)!
    let editor = MaskRasterEditor()
    let added = try editor.applying(points: [MaskPoint(x: 0.5, y: 0.5, label: .foreground)], radius: 0.2, mode: .add, to: png)
    #expect(added != png)
    let erased = try editor.applying(points: [MaskPoint(x: 0.5, y: 0.5, label: .background)], radius: 0.2, mode: .erase, to: added)
    #expect(erased != added)
}

private struct TestRenderer: ShotRenderer {
    let id: String
    var displayName: String { id }
    let capabilities: Set<RendererCapability>

    func canRender(_ request: RenderRequest) async -> Bool { true }

    func render(_ request: RenderRequest) async throws -> RenderResult {
        RenderResult(rendererID: id, outputURL: request.outputDirectory, elapsed: .zero)
    }
}
