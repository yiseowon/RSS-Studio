import Foundation

public protocol LipSyncProcessor: Sendable {
    var id: String { get }
    func visemes(for cue: DialogueCue) async throws -> [VisemeCue]
}

public struct TextVisemeProcessor: LipSyncProcessor {
    public let id = "local.text-viseme"
    public init() {}

    public func visemes(for cue: DialogueCue) async throws -> [VisemeCue] {
        let characters = cue.text.filter { !$0.isWhitespace && !$0.isPunctuation }
        guard !characters.isEmpty else { return [] }
        let span = max(cue.endFrame - cue.startFrame + 1, 1)
        return characters.enumerated().map { index, character in
            let frame = cue.startFrame + min(index * span / characters.count, span - 1)
            return VisemeCue(frame: frame, shape: shape(for: character))
        }
    }

    private func shape(for character: Character) -> String {
        guard let scalar = character.unicodeScalars.first else { return "M" }
        let value = Int(scalar.value)
        if (0xAC00...0xD7A3).contains(value) {
            let vowel = ((value - 0xAC00) % 588) / 28
            if [0, 2, 9].contains(vowel) { return "A" }
            if [1, 3, 5, 7, 10, 11, 15].contains(vowel) { return "E" }
            if [8, 12, 4, 6, 14].contains(vowel) { return "O" }
            if [13, 17, 18].contains(vowel) { return "U" }
            return "I"
        }
        switch character.lowercased() {
        case "a": return "A"
        case "e": return "E"
        case "i", "y": return "I"
        case "o": return "O"
        case "u", "w": return "U"
        default: return "M"
        }
    }
}
