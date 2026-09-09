import Foundation
import Testing
@testable import RSSCore

// Explicit opt-in: validates the full reference-role prompt against the installed Qwen model.
@Test(.enabled(if: ProcessInfo.processInfo.environment["RSS_LIVE_ART_V2"] == "1"))
func artDirectedShotImageGeneration() async throws {
    let root = URL(filePath: FileManager.default.currentDirectoryPath)
    let referenceRoot = root.appending(path: "work/one-note-30s/references")
    let identity = try Data(contentsOf: referenceRoot.appending(path: "hitori.png"))
    let productionFrame = try Data(contentsOf: referenceRoot.appending(path: "episode04-1.jpg"))
    let character = CharacterBible(
        name: "Hitori",
        identityNotes: ["long pink hair", "blue eyes", "blue and yellow cube hair clips at her temple", "pink tracksuit"],
        appearance: .init(hair: "long straight pink hair", face: "simple blue television-anime eyes")
    )
    let style = StyleBible(
        lineArt: .init(notes: "thin controlled outlines with small natural variation"),
        coloring: .init(notes: "flat restrained local colors"),
        shading: .init(notes: "one economical hard-edged cel shadow tone")
    )
    let prompt = ImageEditPromptCompiler().compile(
        direction: "Hitori sits in a Japanese classroom and plays a black electric guitar across her lap. Medium-wide seated eye-level composition; show both hands and the whole guitar clearly.",
        canvas: .init(width: 1920, height: 1080),
        layerKind: .character,
        character: character,
        style: style,
        references: .init(styleImageNumber: 2)
    )
    let modelID = ProcessInfo.processInfo.environment["RSS_LIVE_ART_MODEL"] ?? QwenImageEditRuntime.model
    let variant = modelID == QwenImageEditRuntime.highFidelityModel ? "8bit" : "4bit"
    let output = root.appending(path: "work/art-direction-v2-\(variant)")
    let request = ImageEditRequest(
        sourceData: identity,
        referenceData: [productionFrame],
        prompt: prompt,
        negativePrompt: ImageEditPromptCompiler.negativePrompt,
        width: 1024,
        height: 576,
        steps: 12,
        seed: 209,
        outputDirectory: output
    )
    let result = try await QwenImageEditRuntime.resolve(model: modelID, developmentRoot: root).processor().edit(request)
    let image = output.appending(path: "rss-art-direction-v2.png")
    try result.imageData.write(to: image, options: .atomic)
    try Data(prompt.utf8).write(to: output.appending(path: "prompt.txt"), options: .atomic)
    #expect(FileManager.default.fileExists(atPath: image.path))
}
