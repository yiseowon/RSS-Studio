import Foundation
import Testing
@testable import RSSCore

@Test func directedMotionCannotSilentlyBecomeAManifest() async throws {
    let router = RenderRouter()
    await router.register(ManifestRenderer())
    var project = RSSProject.starter
    project.shots[0].motionPrompt = "blink"
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory)
    await #expect(throws: (any Error).self) { _ = try await router.renderer(for: request) }
}

@Test func trimmingShotUnlinksDeletedAudio() throws {
    let clip = AudioClip(name: "late", source: .init(name: "audio", relativePath: "Assets/a.wav"), startFrame: 70, frameCount: 20)
    var shot = Shot(name: "SH010", frameCount: 96, audioClips: [clip], dialogueCues: [.init(text: "hello", startFrame: 0, endFrame: 20, audioClipID: clip.id)])
    shot.resize(to: 48)
    #expect(shot.dialogueCues[0].audioClipID == nil)
    try RSSProject(name: "resize", shots: [shot]).validate()
}

@Test func invalidCanvasIsRejectedOnDecode() throws {
    var project = RSSProject.starter
    project.canvas.width = 0
    let data = try JSONEncoder.rss.encode(project)
    #expect(throws: (any Error).self) { _ = try ProjectStore().decode(data) }
}

@Test func packagedTakeSurvivesRemovalOfOriginalMovie() throws {
    let original = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).mov")
    let bytes = Data("media fixture".utf8)
    try bytes.write(to: original)
    var project = RSSProject.starter
    project.shots[0].takes = [Take(number: 1, rendererID: "test", status: .completed, outputRelativePath: original.path)]
    let package = try ProjectArchive(project: project).fileWrapper()
    try FileManager.default.removeItem(at: original)
    let loaded = try ProjectArchive(fileWrapper: package)
    let path = try #require(loaded.project.shots[0].takes[0].outputRelativePath)
    defer { try? FileManager.default.removeItem(at: URL(filePath: path).deletingLastPathComponent()) }
    #expect(try Data(contentsOf: URL(filePath: path)) == bytes)
    #expect(path != original.path)
}

@Test func savedProjectPackageReopensFromDiskWithAssetsTakesAndCharacterBindings() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "RSS-Save-Smoke-\(UUID())", directoryHint: .isDirectory)
    let packageURL = root.appending(path: "Production.rssproject", directoryHint: .isDirectory)
    let movieURL = root.appending(path: "final.mov")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let movie = Data("final take bytes".utf8)
    try movie.write(to: movieURL)

    let first = CharacterBible(name: "Mina")
    let second = CharacterBible(name: "Yuna")
    let image = AssetReference(name: "Pair", relativePath: "Assets/pair.png")
    let layer = Layer(name: "Pair", kind: .character, source: image, lockPolicy: .identity, bibleID: first.id, secondaryBibleID: second.id)
    let take = Take(number: 1, rendererID: "test", status: .completed, outputRelativePath: movieURL.path, isPromoted: true)
    let project = RSSProject(name: "Production", characters: [first, second], shots: [Shot(name: "SH010", layers: [layer], takes: [take])])

    try ProjectArchive(project: project, assets: ["pair.png": Data([1, 2, 3])])
        .fileWrapper()
        .write(to: packageURL, options: .atomic, originalContentsURL: nil)
    let reopened = try ProjectArchive(fileWrapper: FileWrapper(url: packageURL, options: .immediate))

    #expect(reopened.project.name == "Production")
    #expect(reopened.project.shots[0].layers[0].bibleID == first.id)
    #expect(reopened.project.shots[0].layers[0].secondaryBibleID == second.id)
    #expect(reopened.assets["pair.png"] == Data([1, 2, 3]))
    let reopenedMovie = try #require(reopened.project.shots[0].takes[0].outputRelativePath)
    #expect(try Data(contentsOf: URL(filePath: reopenedMovie)) == movie)
    try reopened.project.validate()
}

@Test func largeProcessLogsDoNotBlockCompletion() async throws {
    let result = try await cancellableWorker {
        try ProcessExecution.run(URL(filePath: "/bin/sh"), arguments: ["-c", "head -c 2097152 /dev/zero >&2"], timeout: 10)
    }
    #expect(result.0 == 0)
    #expect(result.1.utf8.count <= 32768)
}

@Test func cancellingWorkerTerminatesItsProcess() async throws {
    let task = Task {
        try await cancellableWorker {
            try ProcessExecution.run(URL(filePath: "/bin/sleep"), arguments: ["30"], timeout: 40)
        }
    }
    try await Task.sleep(for: .milliseconds(100))
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
}

@Test func newShotDurationFollowsProjectFrameRate() throws {
    for fps in [24, 30, 60] {
        var project = RSSProject(name: "fps", frameRate: FrameRate(fps))
        project.shots.append(Shot(name: "SH010", frameCount: Int((project.frameRate.value * 2).rounded())))
        try project.validate()
    }
}

@Test func audioMoveAndRemovalKeepDialogueValid() throws {
    let clip = AudioClip(name: "voice", source: .init(name: "voice", relativePath: "Assets/voice.wav"), startFrame: 0, frameCount: 48)
    var shot = Shot(name: "SH010", frameCount: 48, audioClips: [clip], dialogueCues: [.init(text: "hello", startFrame: 0, endFrame: 20, audioClipID: clip.id)])
    shot.moveAudioClip(clip.id, to: 40)
    #expect(shot.audioClips[0].frameCount == 8)
    shot.removeAudioClip(clip.id)
    #expect(shot.dialogueCues[0].audioClipID == nil)
    try RSSProject(name: "audio", shots: [shot]).validate()
}

@Test func ltxRejectsUnsupportedPixelLocksInsteadOfIgnoringThem() {
    let shot = Shot(name: "Locked", layers: [.init(name: "scene", kind: .background, source: .init(name: "scene", relativePath: "Assets/scene.png"), lockPolicy: .hardPixel)])
    #expect(throws: RenderError.self) { try LTXVideoRenderer.validateSupportedControls(shot) }
}

@Test func imagePromptSeparatesIdentityFromDrawingStyle() {
    let character = CharacterBible(
        name: "Mina",
        identityNotes: ["star hair clip on the left"],
        appearance: .init(hair: "short red hair", face: "round green eyes")
    )
    let secondCharacter = CharacterBible(name: "Ryo", identityNotes: ["short blue hair", "gold eyes"])
    let style = StyleBible(lineArt: .init(notes: "thin broken charcoal lines"))
    let prompt = ImageEditPromptCompiler().compile(
        direction: "sits at a classroom desk",
        canvas: .init(width: 1920, height: 1080),
        layerKind: .character,
        character: character,
        secondaryCharacter: secondCharacter,
        style: style,
        references: .init(identityImageNumber: 2, secondaryIdentityImageNumber: 3, styleImageNumber: 4)
    )

    #expect(prompt.contains("IMAGE 2 is an IDENTITY reference only"))
    #expect(prompt.contains("IMAGE 3 is a second IDENTITY reference only"))
    #expect(prompt.contains("Ryo continuity: short blue hair; gold eyes"))
    #expect(prompt.contains("IMAGE 4 is the authoritative STYLE reference only"))
    #expect(prompt.contains("star hair clip on the left"))
    #expect(prompt.contains("thin broken charcoal lines"))
    #expect(prompt.contains("Avoid generic AI-anime styling"))
    #expect(prompt.contains("never retain a portrait panel"))
}

@Test func bibleBindingsSurviveRenderPlansAndLimitTheirScope() throws {
    let mina = CharacterBible(name: "Mina", description: "short red hair")
    let yuna = CharacterBible(name: "Yuna", description: "long blue hair")
    let unused = CharacterBible(name: "Unused")
    let classroom = LocationBible(name: "Classroom", description: "sunlit desks")
    let actor = Layer(name: "Actor Pair", kind: .character, lockPolicy: .identity, bibleID: mina.id, secondaryBibleID: yuna.id)
    let background = Layer(name: "Set", kind: .background, lockPolicy: .style, bibleID: classroom.id)
    let shot = Shot(name: "SH010", layers: [actor, background], performanceBeats: [PerformanceBeat(frame: 12, kind: .gesture, instruction: "raises her left hand", characterBibleID: yuna.id)])
    let project = RSSProject(name: "Bound", characters: [mina, yuna, unused], locations: [classroom], shots: [shot])

    try project.validate()
    let request = RenderRequest(project: project, shotID: shot.id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory)
    let plan = try RenderPlanCompiler().compile(request)

    #expect(plan.characters.map(\.id) == [mina.id, yuna.id])
    #expect(plan.locations.map(\.id) == [classroom.id])
    #expect(plan.layers[0].bibleID == mina.id)
    #expect(plan.layers[0].secondaryBibleID == yuna.id)
    #expect(RenderRequest(plan: plan, outputDirectory: FileManager.default.temporaryDirectory).project.shots[0].layers[0].bibleID == mina.id)
    #expect(RenderRequest(plan: plan, outputDirectory: FileManager.default.temporaryDirectory).project.shots[0].layers[0].secondaryBibleID == yuna.id)
    let prompt = LTXVideoRenderer.composedPrompt(for: shot, project: project)
    #expect(prompt.contains("Character Mina"))
    #expect(prompt.contains("Second character Yuna"))
    #expect(prompt.contains("distinct from Mina"))
    #expect(prompt.contains("Character Yuna alone performs this gesture"))
    #expect(prompt.contains("Do not transfer this action to another character"))
    #expect(prompt.contains("Location Classroom"))
}

@Test func projectRejectsInvalidBibleAndTakeRelationships() {
    let unknown = UUID()
    var invalidBible = RSSProject.starter
    invalidBible.shots[0].layers[0].bibleID = unknown
    #expect(throws: (any Error).self) { try invalidBible.validate() }

    let firstCharacter = CharacterBible(name: "First")
    var duplicateBinding = RSSProject(name: "Duplicate binding", characters: [firstCharacter], shots: [Shot(name: "SH010", layers: [Layer(name: "Pair", kind: .character, bibleID: firstCharacter.id, secondaryBibleID: firstCharacter.id)])])
    #expect(throws: (any Error).self) { try duplicateBinding.validate() }
    duplicateBinding.shots[0].layers[0].secondaryBibleID = unknown
    #expect(throws: (any Error).self) { try duplicateBinding.validate() }

    var invalidBeat = RSSProject.starter
    invalidBeat.shots[0].performanceBeats = [PerformanceBeat(frame: 0, kind: .blink, instruction: "blink", characterBibleID: unknown)]
    #expect(throws: (any Error).self) { try invalidBeat.validate() }

    let duplicateID = UUID()
    let first = Shot(name: "SH010", takes: [Take(id: duplicateID, number: 1, rendererID: "test")])
    let second = Shot(name: "SH020", takes: [Take(id: duplicateID, number: 1, rendererID: "test")])
    #expect(throws: (any Error).self) { try RSSProject(name: "Duplicate", shots: [first, second]).validate() }

    let promoted = Take(number: 1, rendererID: "test", status: .completed, isPromoted: true)
    #expect(throws: (any Error).self) { try RSSProject(name: "Missing", shots: [Shot(name: "SH010", takes: [promoted])]).validate() }
}

@Test func selectedStillRendererCannotAcceptMotionOrDepth() async throws {
    let router = RenderRouter()
    await router.register(ManifestRenderer())
    var project = RSSProject.starter
    project.shots[0].motionPrompt = "blink"
    project.shots[0].preferredRendererID = "local.manifest"
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory)
    await #expect(throws: RenderError.self) { _ = try await router.renderer(for: request) }

    var depthShot = Shot(name: "Depth", layers: [Layer(name: "Actor", kind: .character, source: .init(name: "Actor", relativePath: "Assets/a.png"), depth: .init(name: "Depth", relativePath: "Assets/d.png"))])
    depthShot.motionPrompt = "blink"
    #expect(throws: RenderError.self) { try LTXVideoRenderer.validateSupportedControls(depthShot) }
}

@Test func ltxTurnsContactConstraintsIntoExplicitTimedGuidance() throws {
    let actor = Layer(name: "Mina", kind: .character)
    let cup = Layer(name: "Coffee Cup", kind: .prop)
    let contact = InteractionConstraint(subjectLayerID: actor.id, subjectAnchor: "right hand", objectLayerID: cup.id, objectAnchor: "handle", startFrame: 24, endFrame: 71)
    let shot = Shot(name: "SH010", frameCount: 96, layers: [actor, cup], constraints: [contact], motionPrompt: "Mina drinks coffee")
    try LTXVideoRenderer.validateSupportedControls(shot)
    let prompt = LTXVideoRenderer.composedPrompt(for: shot, project: RSSProject(name: "Contact", shots: [shot]))
    #expect(prompt.contains("Prompt-guided contact timing"))
    #expect(prompt.contains("Mina's right hand"))
    #expect(prompt.contains("Coffee Cup's handle"))
    #expect(prompt.contains("prevent sliding, penetration, or object drift"))
}

@Test func legacyJSONRejectsReferencesItCannotContain() throws {
    var project = RSSProject.starter
    project.shots[0].layers[0].source = AssetReference(name: "Missing", relativePath: "Assets/missing.png")
    let wrapper = FileWrapper(regularFileWithContents: try JSONEncoder.rss.encode(project))
    #expect(throws: ProjectStoreError.self) { try ProjectArchive(fileWrapper: wrapper) }
}

@Test func extractedTakeMediaIsOwnedByDocumentSession() throws {
    let original = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).mov")
    try Data("take".utf8).write(to: original)
    defer { try? FileManager.default.removeItem(at: original) }
    var project = RSSProject.starter
    project.shots[0].takes = [Take(number: 1, rendererID: "test", status: .completed, outputRelativePath: original.path)]
    let wrapper = try ProjectArchive(project: project).fileWrapper()
    var loaded: ProjectArchive? = try ProjectArchive(fileWrapper: wrapper)
    let directory = try #require(loaded?.mediaSession?.directory)
    #expect(FileManager.default.fileExists(atPath: directory.path))
    loaded = nil
    #expect(!FileManager.default.fileExists(atPath: directory.path))
}

@Test func ltxRuntimeFallsBackToInstalledBackendWhenDevelopmentPathIsMissing() throws {
    let support = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: support) }
    let installed = support.appending(path: "RSS Studio/Backends/LTX25MLX")
    let executable = installed.appending(path: ".venv/bin/ltx-2-mlx")
    let model = installed.appending(path: "model")
    let ffmpeg = support.appending(path: "ffmpeg")
    let gemma = support.appending(path: "gemma")
    for file in [executable, model.appending(path: "transformer-distilled.safetensors"), model.appending(path: "spatial_upscaler_x2_v1_1.safetensors"), ffmpeg] {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: file)
    }
    try FileManager.default.createDirectory(at: gemma, withIntermediateDirectories: true)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ffmpeg.path)

    let runtime = LTXVideoRuntime.resolve(
        environment: ["RSS_FFMPEG": ffmpeg.path, "RSS_LTX_GEMMA_CACHE": gemma.path],
        applicationSupport: support,
        developmentRoot: support.appending(path: "missing-source-tree")
    )
    #expect(runtime.executableURL == executable)
    #expect(runtime.modelURL == model)
    #expect(runtime.isReady)
}

@Test func productionStyleReferencesPreferSceneFramesAndRemoveDuplicates() {
    let portrait = AssetReference(name: "Character Sheet", relativePath: "Assets/portrait.png")
    let frame = AssetReference(name: "Production Frame", relativePath: "Assets/frame.png")
    let duplicate = BibleReference(asset: frame, role: .style, approval: .approved)
    let style = StyleBible(
        characterDesign: .init(references: [.init(asset: portrait, role: .style, approval: .approved)]),
        backgroundArt: .init(references: [duplicate]),
        compositing: .init(references: [duplicate])
    )

    #expect(style.approvedProductionReferences == [frame, portrait])
}
