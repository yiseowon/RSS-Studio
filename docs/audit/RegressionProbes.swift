import Foundation
import Testing
@testable import RSSCore

// Temporary audit probes: these assert the desired safe behavior.
@Test func auditDirectedMotionMustNotFallBackToManifest() async throws {
    let router = RenderRouter()
    await router.register(ManifestRenderer())
    var project = RSSProject.starter
    project.shots[0].motionPrompt = "blink"
    let request = RenderRequest(project: project, shotID: project.shots[0].id, quality: .preview, outputDirectory: FileManager.default.temporaryDirectory)
    await #expect(throws: (any Error).self) { _ = try await router.renderer(for: request) }
}

@Test func auditNewShotAt60FPSMustBeSaveable() throws {
    var project = RSSProject(name: "60fps", frameRate: FrameRate(60))
    project.shots.append(Shot(name: "SH010")) // Same construction as EditorView.addShot.
    #expect(throws: Never.self) { _ = try ProjectStore().encode(project) }
}

@Test func auditResizeMustClearRemovedAudioReferences() throws {
    let clip = AudioClip(name: "late", source: .init(name: "audio", relativePath: "Assets/a.wav"), startFrame: 70, frameCount: 20)
    var shot = Shot(name: "SH010", frameCount: 96, audioClips: [clip], dialogueCues: [.init(text: "hello", startFrame: 0, endFrame: 20, audioClipID: clip.id)])
    shot.resize(to: 48)
    let project = RSSProject(name: "resize", shots: [shot])
    #expect(throws: Never.self) { _ = try ProjectStore().encode(project) }
}

@Test func auditInvalidCanvasMustBeRejectedOnDecode() throws {
    var project = RSSProject.starter
    project.canvas.width = 0
    let data = try JSONEncoder.rss.encode(project)
    #expect(throws: (any Error).self) { _ = try ProjectStore().decode(data) }
}

@Test func auditRejectLayerMustNotLeaveDanglingTracks() throws {
    var project = RSSProject.starter
    let id = project.shots[0].layers[0].id
    project.shots[0].tracks = [.init(name: "transform", layerID: id)]
    project.shots[0].layers.remove(at: 0) // Same removal as LayerInspector.reject.
    #expect(throws: Never.self) { _ = try ProjectStore().encode(project) }
}
