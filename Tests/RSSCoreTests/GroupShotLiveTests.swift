import Foundation
import Testing
@testable import RSSCore

// Explicit opt-in: uses three reference images and the installed 8-bit model.
@Test(.enabled(if: ProcessInfo.processInfo.environment["RSS_LIVE_GROUP_SHOT"] == "1"))
func tokyoStationHeadlockGroupShot() async throws {
    let root = URL(filePath: FileManager.default.currentDirectoryPath)
    let references = root.appending(path: "work/one-note-30s/references")
    let hitori = try Data(contentsOf: references.appending(path: "hitori.png"))
    let ryo = try Data(contentsOf: references.appending(path: "ryo.png"))
    let style = try Data(contentsOf: references.appending(path: "episode04-2.jpg"))
    let output = root.appending(path: "work/tokyo-station-headlock-8bit")
    let prompt = """
    IMAGE 1 is the exact identity reference for Hitori Gotoh only: the petite pink-haired girl with blue eyes, blue and yellow cube hair clips, pink tracksuit, dark pleated skirt, black socks and brown loafers. Preserve her face, hair, costume and proportions, but do not copy the standing pose or transparent background.
    IMAGE 2 is the exact identity reference for Ryo Yamada only: the taller slim blue-haired girl with golden eyes, dark navy cardigan over a white shirt with a black ribbon, dark pleated skirt, black tights and brown loafers. Preserve her face, short blue hair, costume and proportions, but do not copy the standing pose or transparent background.
    IMAGE 3 is the authoritative drawing-style reference only. Match its thin controlled line work, simple television-animation facial construction, restrained flat local colors, single hard-edged cel shadow tone and economical detail. Do not copy its people, pose, room, guitar or composition.
    Create one complete 16:9 television-anime frame in the open plaza directly in front of the red-brick Marunouchi facade of Tokyo Station in daytime. The station building, plaza paving, a few distant pedestrians and a clear sky establish the location without text or logos.
    Show exactly two girls in a playful medium-wide full-body two-shot. Ryo stands on the left and casually holds Hitori in a gentle comedic side headlock with one arm around Hitori's upper shoulders and neck. Ryo has a small deadpan amused smile. Hitori is on the right, bent slightly sideways under Ryo's arm with a panicked embarrassed expression and both hands lightly trying to pull the arm away. The pose must read clearly as friendly slapstick between bandmates, with both faces fully visible. Keep arms and hands anatomically readable and keep the two identities separate.
    No additional foreground characters, no fused bodies, no swapped hair colors, no costume exchange, no guitar, no portrait panel, no border and no empty margins.
    """
    let request = ImageEditRequest(
        sourceData: hitori,
        referenceData: [ryo, style],
        prompt: prompt,
        negativePrompt: ImageEditPromptCompiler.negativePrompt + ", violence, injury, choking, fused bodies, duplicate people, swapped identity, colored outline halo",
        width: 1024,
        height: 576,
        steps: 12,
        seed: 317,
        outputDirectory: output
    )
    let processor = try QwenImageEditRuntime.resolve(model: QwenImageEditRuntime.highFidelityModel, developmentRoot: root).processor()
    let result = try await processor.edit(request)
    let image = output.appending(path: "ryo-headlocks-hitori-tokyo-station.png")
    try result.imageData.write(to: image, options: .atomic)
    try Data(prompt.utf8).write(to: output.appending(path: "prompt.txt"), options: .atomic)
    let review = """
    HUMAN REVIEW REQUIRED
    [ ] Exactly two characters are visible and their identities are not mixed.
    [ ] The friendly side headlock pose is readable; faces, arms, and hands are coherent.
    [ ] Tokyo Station plaza is recognizable and there is no guitar or portrait border.
    [ ] The result reads as flat television cel animation rather than glossy 3D rendering.

    After reviewing the image, rerun with RSS_LIVE_GROUP_SHOT_APPROVED=1 to record an approved result.
    """
    try Data(review.utf8).write(to: output.appending(path: "review-checklist.txt"), options: .atomic)
    #expect(FileManager.default.fileExists(atPath: image.path))
    #expect(
        ProcessInfo.processInfo.environment["RSS_LIVE_GROUP_SHOT_APPROVED"] == "1",
        "Generated an artifact for human review at \(image.path); this probabilistic result must not pass on file existence alone."
    )
}
