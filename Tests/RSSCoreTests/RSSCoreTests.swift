import Foundation
import AVFoundation
import CoreImage
import Testing
@testable import RSSCore

@Test func projectRoundTripPreservesProductionData() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let url = root.appending(path: "sample.rssproject")
    var project = RSSProject.starter
    project.characters = [CharacterBible(name: "Mina", identityNotes: ["amber eyes"])]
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

@Test func projectPackageCarriesAssetsAndReadsLegacyJSON() throws {
    var project = RSSProject.starter
    let reference = AssetReference(name: "Reference", relativePath: "Assets/reference.png")
    project.shots[0].layers[0].source = reference
    let mask = AssetReference(name: "Mask", relativePath: "Assets/mask.png")
    project.shots[0].layers[0].mask = mask
    project.shots[0].layers[0].maskPoints = [MaskPoint(x: 0.5, y: 0.5, label: .foreground)]
    let archive = ProjectArchive(project: project, assets: ["reference.png": Data([1, 2, 3]), "mask.png": Data([4, 5, 6])])
    let decoded = try ProjectArchive(fileWrapper: archive.fileWrapper())
    #expect(decoded.project == project)
    #expect(decoded.assets["reference.png"] == Data([1, 2, 3]))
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
}

@Test func cameraTracksAndInteractionConstraintsValidate() throws {
    let actor = Layer(name: "Actor", kind: .character)
    let cup = Layer(name: "Cup", kind: .prop)
    let camera = Track(name: "Camera", target: .camera, keyframes: [Keyframe(frame: 0, values: ["fov": 35])])
    let contact = InteractionConstraint(subjectLayerID: actor.id, subjectAnchor: "leftHand", objectLayerID: cup.id, objectAnchor: "handle", startFrame: 12, endFrame: 36)
    let project = RSSProject(name: "Interaction", shots: [Shot(name: "SH010", layers: [actor, cup], tracks: [camera], constraints: [contact])])
    try project.validate()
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

@Test func maskPointsAreNormalizedAndProcessorRequiresAPrompt() async {
    let point = MaskPoint(x: 2, y: -1, label: .foreground)
    #expect(point.x == 1)
    #expect(point.y == 0)
    let processor = SAM21MLXProcessor(pythonURL: URL(filePath: "/missing"), workerURL: URL(filePath: "/missing"), sourceRoot: URL(filePath: "/missing"), weightsURL: URL(filePath: "/missing"))
    let request = AssetProcessRequest(source: AssetReference(name: "A", relativePath: "Assets/a.png"), sourceData: Data(), points: [], outputDirectory: FileManager.default.temporaryDirectory)
    await #expect(throws: AssetProcessingError.self) { try await processor.process(request) }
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
