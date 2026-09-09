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
    let style = StyleBible(lineArt: .init(notes: "thin broken charcoal lines"))
    let prompt = ImageEditPromptCompiler().compile(
        direction: "sits at a classroom desk",
        canvas: .init(width: 1920, height: 1080),
        layerKind: .character,
        character: character,
        style: style,
        references: .init(identityImageNumber: 2, styleImageNumber: 3)
    )

    #expect(prompt.contains("IMAGE 2 is an IDENTITY reference only"))
    #expect(prompt.contains("IMAGE 3 is the authoritative STYLE reference only"))
    #expect(prompt.contains("star hair clip on the left"))
    #expect(prompt.contains("thin broken charcoal lines"))
    #expect(prompt.contains("Avoid generic AI-anime styling"))
    #expect(prompt.contains("never retain a portrait panel"))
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
