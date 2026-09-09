import Foundation
import Testing
@testable import RSSCore

@Test(.enabled(if: ProcessInfo.processInfo.environment["RSS_ONE_NOTE"] == "1"))
func oneNoteThirtySecondProduction() async throws {
    let root = URL(filePath: FileManager.default.currentDirectoryPath)
    let output = root.appending(path: "work/one-note-30s")
    let phase = ProcessInfo.processInfo.environment["RSS_ONE_NOTE_PHASE"] ?? "images"
    let cast = ["hitori", "nijika", "ryo", "kita"]
    let references = try Dictionary(uniqueKeysWithValues: cast.map { ($0, try Data(contentsOf: output.appending(path: "references/\($0).png"))) })
    let room = "A small Japanese band rehearsal room, warm tan acoustic wall panels above dark red lower wall panels, black guitar amplifiers, a simple drum kit behind the characters, neutral soft indoor light."
    let style = "Match the supplied Bocchi the Rock television anime character drawings exactly: same costume, simple facial proportions, thin controlled outlines, flat local colors, only one hard-edged shadow tone. Minimal highlights. No glossy surfaces, realistic volumetric shading, airbrushed gradients, dramatic lighting, 3D render, text, labels, colored outline halos, borders, panels or empty margins. Full 16:9 single anime frame."
    let scenes: [(names: [String], image: String, motion: String, lines: [(Int, Int, String)])] = [
        (["hitori", "nijika"], "Two-shot at seated eye level. Image 1 is Hitori in her pink tracksuit and dark pleated skirt, seated on the left with a black electric guitar across her lap, looking nervous. Image 2 is Nijika, blonde side ponytail, dark vest and red bow, on the right smiling reassuringly and holding one drumstick upright. Both characters visible waist-up, do not swap their faces or costumes.", "The blonde girl gently raises the drumstick once and speaks reassuringly with a small smile. The pink-haired guitarist glances toward her, blinks nervously, and tightens her grip a little. Both remain in place, small restrained 2D gestures. Locked camera.", [(12, 132, "니지카  ·  봇치, 오늘은 한 음만 편하게 쳐 봐!")]),
        (["hitori"], "Close-up of Hitori, pink tracksuit, long pink hair, blue eyes and blue/yellow cube hair clips. She looks downward nervously, mouth tiny and closed, shoulders slightly raised. Her right hand holding a guitar pick and the top edge of her black guitar are visible at the bottom. No other person. Eye-level frontal close-up.", "The pink-haired girl hesitates before playing, slowly lifts her pick hand a little, then freezes nervously and blinks. Her gaze shifts down toward the guitar. Keep her mouth mostly closed: this is an internal thought. Small 2D acting, fixed composition.", [(6, 70, "히토리  ·  한 음…"), (72, 140, "그 한 음으로 제 인생이 평가되는 건가요…")]),
        (["ryo"], "Medium shot of Ryo Yamada alone, short blue hair, golden eyes, dark cardigan over white shirt and dark skirt. She sits with a white electric bass across her lap, looking deadpan toward the left, one hand loosely raised with the index finger up as if giving casual advice. Keep both hands anatomically simple.", "The blue-haired bassist casually raises her index finger, makes a small deadpan speaking motion, then lowers her hand. She blinks once and keeps an otherwise impassive expression. Bass remains rigid on her lap. Locked camera, small 2D motion.", [(12, 132, "료  ·  실수하면 재즈라고 하면 돼.")]),
        (["kita", "hitori"], "Medium two-shot. Image 1 is Kita, red shoulder-length hair, yellow-green eyes, beige cardigan, red bow; she is on the left with hands clasped near her chest, smiling warmly. Image 2 is Hitori in pink tracksuit on the right holding a black guitar, looking shy and overwhelmed. Both seated, do not fuse them or exchange designs.", "The red-haired girl leans forward slightly with clasped hands and smiles brightly while speaking, then gives a small encouraging clap. The pink-haired guitarist blinks and recoils only a little with an embarrassed expression. Keep both seated and separate. No camera motion.", [(5, 88, "키타  ·  괜찮아! 내가 제일 먼저 박수 칠게!"), (91, 140, "히토리  ·  아직 안 쳤는데…!")]),
        (["hitori", "nijika"], "Medium two-shot: Hitori on the left in pink tracksuit, seated with her black electric guitar, right hand ready to strike a string and left hand on its neck. Nijika on the right in dark vest and red bow watching with a warm smile, one drumstick in hand. Same simple rehearsal room and costumes, no additional characters.", "At the start the pink-haired guitarist strikes the strings once, then relaxes her shoulders and shows a tiny relieved smile. The blonde girl gives a small approving nod and speaks cheerfully. The guitarist then widens her eyes with comic apprehension. Both remain seated in the same places. Stable 2D outlines, locked camera.", [(48, 94, "니지카  ·  좋아! 이제 두 음!"), (98, 140, "히토리  ·  난이도가 두 배…!")])
    ]
    var project = RSSProject(name: "한 음만 — 30초")
    var assets: [String: Data] = [:]
    for name in cast {
        assets["\(name).png"] = references[name]
        project.characters.append(CharacterBible(name: name.capitalized, references: [.init(asset: .init(name: name, relativePath: "Assets/\(name).png"), approval: .approved)]))
    }
    for (index, scene) in scenes.enumerated() {
        let name = String(format: "SH%03d", (index + 1) * 10)
        let folder = output.appending(path: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let still = folder.appending(path: "start.png")
        try Data("\(phase): \(name)".utf8).write(to: output.appending(path: "progress.txt"), options: .atomic)
        if phase == "repair", index == 4 {
            // Return to the opening setup for the punchline; keep room/character continuity.
            try Data(contentsOf: output.appending(path: "SH010/start.png")).write(to: still, options: .atomic)
        }
        if phase == "repair", [0, 3].contains(index), !FileManager.default.fileExists(atPath: folder.appending(path: "repaired.txt").path) {
            let original = try Data(contentsOf: still)
            let correction = "Edit this frame, keeping exactly the same two people, positions, poses, instruments and room. Correct the pink-haired girl Hitori: bright BLUE irises, very long straight light pink hair, and the distinctive small BLUE and YELLOW cube hair clips together at her temple. Do not give her red or brown eyes. Keep her pink tracksuit. The other girl keeps her own eye color and costume. If the other girl is blonde Nijika, she has red eyes, a long side ponytail and one prominent triangular cowlick above her head. Simplify the rendering into flat television anime cels: remove glossy gradients from skin and hair, reduce each shadow to one flat shape, preserve thin simple outlines and simple faces. Do not add text."
            let request = ImageEditRequest(sourceData: original, referenceData: [references["hitori"]!], prompt: "Image 1 is the scene to edit. Image 2 is the authoritative Hitori character drawing: copy her face construction, blue eyes, exact hair clips and thin flat cel drawing into the pink-haired character in image 1, retaining the seated pose. Do not copy the standing pose or plain background from image 2. \(correction)", width: 1024, height: 576, steps: 12, seed: 180 + index, outputDirectory: folder.appending(path: "repair"))
            let result = try await QwenImageEditRuntime.resolve(developmentRoot: root).processor().edit(request)
            try original.write(to: folder.appending(path: "before-repair.png"))
            try result.imageData.write(to: still, options: .atomic)
            try Data(correction.utf8).write(to: folder.appending(path: "repaired.txt"))
        }
        if !FileManager.default.fileExists(atPath: still.path) {
            guard phase == "images" else { throw CocoaError(.fileNoSuchFile) }
            let request = ImageEditRequest(sourceData: references[scene.names[0]]!, referenceData: scene.names.dropFirst().compactMap { references[$0] }, prompt: "\(scene.image) \(room) \(style)", width: 1024, height: 576, steps: 12, seed: 80 + index, outputDirectory: folder.appending(path: "image"))
            let result = try await QwenImageEditRuntime.resolve(developmentRoot: root).processor().edit(request)
            try result.imageData.write(to: still, options: .atomic)
        }
        let assetName = "\(name).png"
        assets[assetName] = try Data(contentsOf: still)
        var shot = Shot(name: name, frameCount: 144, layers: [Layer(name: "Scene", kind: .character, source: .init(name: name, relativePath: "Assets/\(assetName)"), lockPolicy: .identity)], motionPrompt: scene.motion, motionSeed: 80 + index)
        shot.dialogueCues = scene.lines.map { DialogueCue(text: $0.2, startFrame: $0.0, endFrame: $0.1) }
        let soundName = "\(name)-sound.wav"
        if let sound = try? Data(contentsOf: folder.appending(path: "sound.wav")) {
            assets[soundName] = sound
            shot.audioClips = [AudioClip(name: "Original sound cues", source: .init(name: soundName, relativePath: "Assets/\(soundName)"), startFrame: 0, frameCount: 144)]
        }
        project.shots.append(shot)
        if phase == "video" {
            let checkpoint = folder.appending(path: "take.json")
            if let data = try? Data(contentsOf: checkpoint), let take = try? JSONDecoder().decode(Take.self, from: data), let path = take.outputRelativePath, FileManager.default.fileExists(atPath: path) {
                project.shots[index].takes = [take]
            } else {
                let request = RenderRequest(project: project, shotID: shot.id, quality: .final, outputDirectory: folder.appending(path: "video"), assets: assets)
                let result = try await LTXVideoRenderer(runtime: .resolve(developmentRoot: root)).render(request)
                let take = Take(number: 1, rendererID: result.rendererID, status: .completed, outputRelativePath: result.outputURL.path, isPromoted: true, renderPlan: try RenderPlanCompiler().compile(request))
                try JSONEncoder().encode(take).write(to: checkpoint, options: .atomic)
                project.shots[index].takes = [take]
            }
        }
    }
    try ProjectArchive(project: project, assets: assets).fileWrapper().write(to: output.appending(path: "One Note.rssproject"), options: .atomic, originalContentsURL: nil)
    if phase == "video" { try await SequenceExporter().export(project, to: output.appending(path: "picture-master.mov")) }
    try Data("\(phase): complete".utf8).write(to: output.appending(path: "progress.txt"), options: .atomic)
}
