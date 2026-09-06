import Foundation

public struct SubtitleExporter: Sendable {
    public init() {}

    public func contents(for project: RSSProject) -> String {
        var shotOffset = 0
        var entries: [(start: Int, end: Int, text: String)] = []
        let names = Dictionary(uniqueKeysWithValues: project.characters.map { ($0.id, $0.name) })

        for shot in project.shots {
            for cue in shot.dialogueCues.sorted(by: { $0.startFrame < $1.startFrame }) where !cue.text.isEmpty {
                let speaker = cue.characterID.flatMap { names[$0] }
                let text = speaker.map { "\($0): \(cue.text)" } ?? cue.text
                entries.append((shotOffset + cue.startFrame, shotOffset + cue.endFrame + 1, text))
            }
            shotOffset += shot.frameCount
        }

        return entries.enumerated().map { index, entry in
            "\(index + 1)\n\(timestamp(frame: entry.start, rate: project.frameRate.value)) --> \(timestamp(frame: entry.end, rate: project.frameRate.value))\n\(entry.text)"
        }.joined(separator: "\n\n") + (entries.isEmpty ? "" : "\n")
    }

    public func export(_ project: RSSProject, to outputURL: URL) throws {
        try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents(for: project).write(to: outputURL, atomically: true, encoding: .utf8)
    }

    private func timestamp(frame: Int, rate: Double) -> String {
        let milliseconds = Int((Double(frame) / rate * 1_000).rounded())
        let hours = milliseconds / 3_600_000
        let minutes = milliseconds / 60_000 % 60
        let seconds = milliseconds / 1_000 % 60
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, milliseconds % 1_000)
    }
}
