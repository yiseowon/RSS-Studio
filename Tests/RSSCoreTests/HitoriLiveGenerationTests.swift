import Foundation
import Testing
@testable import RSSCore

// Explicit opt-in: this uses the installed models and can take several minutes.
@Test(.enabled(if: ProcessInfo.processInfo.environment["RSS_LIVE_HITORI"] == "1"))
func hitoriClassroomGuitarLiveGeneration() async throws {
    let root = URL(filePath: FileManager.default.currentDirectoryPath)
    let output = root.appending(path: ProcessInfo.processInfo.environment["RSS_LIVE_OUTPUT"] ?? "work/hitori-classroom-guitar-test")
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let still = output.appending(path: "start.png")
    if !FileManager.default.fileExists(atPath: still.path) {
        let reference = try Data(contentsOf: root.appending(path: "work/goto-hitori-reference.webp"))
        let prompt = "Use the supplied image as the exact Hitori Gotoh character and drawing reference from Bocchi the Rock. Preserve her pink hair, blue eyes, blue and yellow cube hair clips, facial construction, line variation, flat colors and simple cel shadows. Create a complete widescreen classroom scene: Hitori sits on a classroom chair, holding and playing a black electric guitar across her lap. Her left hand rests on the fretboard and her right hand is over the strings. Medium wide three-quarter view at seated eye level, entire guitar and both hands clearly visible. Desks, chalkboard and classroom windows fill the background naturally. Match the original television animation drawing; no glossy rendering, extra hair highlights, painterly gradients, borders, blank margins, portrait panels or text."
        let request = ImageEditRequest(sourceData: reference, prompt: prompt, width: 1024, height: 576, steps: 20, seed: 42, outputDirectory: output.appending(path: "image"))
        let result = try await QwenImageEditRuntime.resolve(developmentRoot: root).processor().edit(request)
        try result.imageData.write(to: still)
    }
    if ProcessInfo.processInfo.environment["RSS_LIVE_VIDEO"] != "1" { return }
    let source = AssetReference(name: "Hitori classroom guitar", relativePath: "Assets/start.png")
    var shot = Shot(name: "SH010", frameCount: 144, layers: [Layer(name: "Hitori classroom", kind: .character, source: source, lockPolicy: .identity)])
    shot.motionPrompt = "Seated Hitori plays her electric guitar for six seconds. Her right wrist repeatedly strums across the strings in small controlled strokes, while her left fingers change chord positions on the fretboard. She looks down at the guitar and blinks once. Her body stays seated on the chair with subtle breathing. The guitar retains its rigid shape and stays resting on her lap. Locked medium wide camera."
    shot.motionSeed = 42
    var project = RSSProject(name: "Hitori Classroom Guitar — 6s Test", shots: [shot])
    let request = RenderRequest(project: project, shotID: shot.id, quality: .final, outputDirectory: output.appending(path: "video"), assets: ["start.png": try Data(contentsOf: still)])
    let result = try await LTXVideoRenderer(runtime: .resolve(developmentRoot: root)).render(request)
    project.shots[0].takes = [Take(number: 1, rendererID: result.rendererID, status: .completed, outputRelativePath: result.outputURL.path, renderPlan: try RenderPlanCompiler().compile(request))]
    let archive = ProjectArchive(project: project, assets: request.assets)
    try archive.fileWrapper().write(to: output.appending(path: "Hitori Guitar.rssproject"), options: .atomic, originalContentsURL: nil)
    try Data(result.outputURL.path.utf8).write(to: output.appending(path: "result-path.txt"))
    #expect(FileManager.default.fileExists(atPath: result.outputURL.path))
}
