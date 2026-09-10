import Foundation
import Testing
@testable import RSSCore

// Explicit opt-in: this uses the installed 8-bit Qwen, LTX, and optional MLX Final finisher.
@Test(.enabled(if: ProcessInfo.processInfo.environment["RSS_LIVE_ALYA"] == "1"))
func alyaAfterSchoolClassroomTenSecondGeneration() async throws {
    let root = URL(filePath: FileManager.default.currentDirectoryPath)
    let referenceURL = URL(filePath: try #require(ProcessInfo.processInfo.environment["RSS_ALYA_REFERENCE"]))
    let output = root.appending(path: ProcessInfo.processInfo.environment["RSS_LIVE_OUTPUT"] ?? "work/alya-classroom-10s")
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

    let referenceData = try Data(contentsOf: referenceURL)
    let still = output.appending(path: "start.png")
    if !FileManager.default.fileExists(atPath: still.path) {
        let imagePrompt = """
        Image 1 is the authoritative identity and costume reference for Alya from Roshidere. Create one complete 16:9 television-anime frame. After school in a quiet Japanese high-school classroom, Alya sits sideways at a desk beside a large window. Medium waist-up three-quarter shot at seated eye level. She holds a small folded handwritten note in both hands just above the desk and looks at it with a restrained, slightly embarrassed smile. Warm late-afternoon light, rows of desks and a chalkboard receding naturally behind her. Preserve her exact silver-white long hair, single curved ahoge, blue eyes, red ribbon ornament, beige blazer with gold cuff trim, dark vest, large red-and-white neck bow, face construction and slim proportions. Use clean thin controlled outlines, flat local colors and one simple hard-edged cel-shadow tone matching the supplied official 2D character drawing. Keep the full frame coherent with no portrait panel, black bars, blank margins, text, subtitles, logo or watermark. No glossy 3D rendering, airbrushed skin, excessive hair highlights, painterly gradients, photorealism, extra fingers or deformed hands.
        """
        let processor = try QwenImageEditRuntime.resolve(model: QwenImageEditRuntime.highFidelityModel, developmentRoot: root).processor()
        let request = ImageEditRequest(sourceData: referenceData, prompt: imagePrompt, width: 1024, height: 576, steps: 20, seed: 731, outputDirectory: output.appending(path: "image"))
        let result = try await processor.edit(request)
        try result.imageData.write(to: still, options: .atomic)
    }

    let character = CharacterBible(
        name: "Alya",
        description: "Silver-white long hair, blue eyes, curved ahoge, red ribbon ornament, beige school blazer and red-white neck bow",
        references: [.init(asset: .init(name: "Alya reference", relativePath: "Assets/alya-reference.webp"), role: .fullBody, approval: .approved)],
        identityNotes: ["Keep the face, hair silhouette, blue irises, ahoge and uniform exact in every frame"]
    )
    let directions = [
        "Alya remains seated beside the classroom window and quietly reads the same small folded note held in both hands. She blinks once naturally and lowers the note only a few centimeters toward the desk. A light breeze gives only the ends of her silver hair and red ribbon a small delayed sway. Both hands keep holding the rigid paper with stable fingers. Restrained hand-drawn 2D acting, stable face and uniform, locked eye-level camera, no walking, no body translation, no zoom, no audio.",
        "Continue seamlessly from the supplied frame. Alya remains seated and keeps holding the same note. She briefly moves only her blue-eyed gaze toward the classroom door without turning her body, returns her gaze to the note, then forms a very small embarrassed closed-mouth smile. Her silver hair settles gently. Stable hands, paper, face and uniform. Restrained hand-drawn 2D acting, locked camera, no walking, no body translation, no zoom, no audio."
    ]
    var assets = ["alya-reference.webp": referenceData, "segment-1-start.png": try Data(contentsOf: still)]
    var shots: [Shot] = []
    let projectID = UUID()
    let runtime = LTXVideoRuntime.resolve(developmentRoot: root)
    let finishingRuntime = RealESRGANMLXRuntime.resolve(developmentRoot: root)
    let finisher: any VideoFinisher = finishingRuntime.isReady
        ? RealESRGANMLXVideoFinisher(runtime: finishingRuntime)
        : LanczosVideoFinisher(ffmpegURL: runtime.ffmpegURL)
    for index in 0..<2 {
        let assetName = "segment-\(index + 1)-start.png"
        let scene = AssetReference(name: "Alya classroom segment \(index + 1)", relativePath: "Assets/\(assetName)")
        var shot = Shot(
            name: index == 0 ? "SH010 — 쪽지를 읽다" : "SH020 — 문 쪽을 바라보다",
            frameCount: 120,
            layers: [Layer(name: "Alya classroom", kind: .character, source: scene, lockPolicy: .identity, bibleID: character.id)],
            motionPrompt: directions[index],
            motionSeed: 731 + index,
            motionQuality: .high,
            performanceBeats: index == 0
                ? [PerformanceBeat(frame: 68, kind: .blink, instruction: "closes and reopens both eyes once naturally", characterBibleID: character.id)]
                : [PerformanceBeat(frame: 40, kind: .gaze, instruction: "moves only her eyes briefly toward the classroom door, then returns to the note", characterBibleID: character.id), PerformanceBeat(frame: 86, kind: .expression, instruction: "forms a very small embarrassed closed-mouth smile", characterBibleID: character.id)]
        )
        let renderProject = RSSProject(id: projectID, name: "Alya — 방과 후의 쪽지", characters: [character], shots: [shot])
        let request = RenderRequest(project: renderProject, shotID: shot.id, quality: .final, outputDirectory: output.appending(path: "video-\(index + 1)"), assets: assets)
        let segmentMovie = output.appending(path: "segment-\(index + 1).mov")
        if !FileManager.default.fileExists(atPath: segmentMovie.path) {
            let result = try await LTXVideoRenderer(runtime: runtime, finalFinisher: finisher).render(request)
            try FileManager.default.copyItem(at: result.outputURL, to: segmentMovie)
        }
        shot.takes = [Take(number: 1, rendererID: "local.ltx-2.5-mlx", status: .completed, outputRelativePath: segmentMovie.path, notes: "Final · \(finisher.id)", isPromoted: true, renderPlan: try RenderPlanCompiler().compile(request))]
        shots.append(shot)
        if index == 0 {
            let nextFrame = try await VideoRangePatcher().framePNG(from: segmentMovie, atFrame: 119, frameRate: FrameRate(24))
            assets["segment-2-start.png"] = nextFrame
            try nextFrame.write(to: output.appending(path: "segment-2-start.png"), options: .atomic)
        }
    }

    let savedProject = RSSProject(id: projectID, name: "Alya — 방과 후의 쪽지", characters: [character], shots: shots)
    let movie = output.appending(path: "Alya Classroom 10s.mov")
    try? FileManager.default.removeItem(at: movie)
    try await SequenceExporter().export(savedProject, to: movie)
    try ProjectArchive(project: savedProject, assets: assets).fileWrapper().write(to: output.appending(path: "Alya Classroom 10s.rssproject"), options: .atomic, originalContentsURL: nil)
    #expect(FileManager.default.fileExists(atPath: movie.path))
}
