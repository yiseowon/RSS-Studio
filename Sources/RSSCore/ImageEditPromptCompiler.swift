import Foundation

public struct ImageEditReferencePlan: Equatable, Sendable {
    public var identityImageNumber: Int?
    public var secondaryIdentityImageNumber: Int?
    public var styleImageNumber: Int?

    public init(identityImageNumber: Int? = nil, secondaryIdentityImageNumber: Int? = nil, styleImageNumber: Int? = nil) {
        self.identityImageNumber = identityImageNumber
        self.secondaryIdentityImageNumber = secondaryIdentityImageNumber
        self.styleImageNumber = styleImageNumber
    }
}

public struct ImageEditPromptCompiler: Sendable {
    public static let negativePrompt = "generic AI anime, 3D render, semi-realistic rendering, plastic skin, glossy eyes, airbrushed gradients, bloom, excessive rim light, bokeh, hyper-detailed hair, texture noise, inconsistent line weight, extra accessories, character redesign, deformed hands, extra fingers, text, watermark, logo, border, portrait panel, black bars"

    public init() {}

    public func compile(
        direction: String,
        canvas: Canvas,
        layerKind: LayerKind,
        character: CharacterBible?,
        secondaryCharacter: CharacterBible? = nil,
        style: StyleBible,
        references: ImageEditReferencePlan
    ) -> String {
        var instructions = [
            "IMAGE 1 is the content source. Create one complete \(canvas.width):\(canvas.height) shot that fills every edge; generate missing scenery naturally and never retain a portrait panel, border, black bar, or empty margin.",
            "Keep composition, character identity, and rendering style separate. Do not average subjects, costumes, poses, or framing across reference images."
        ]

        if let number = references.identityImageNumber {
            instructions.append("IMAGE \(number) is an IDENTITY reference only. Copy its facial construction, hair silhouette, body proportions, costume and identifying details. Do not copy its pose, crop, background, lighting, or drawing style.")
        }
        if let character {
            let facts = characterFacts(character)
            if !facts.isEmpty { instructions.append("Character continuity: \(facts.joined(separator: "; ")).") }
        }
        if let number = references.secondaryIdentityImageNumber {
            instructions.append("IMAGE \(number) is a second IDENTITY reference only. Keep this person separate from the first character; copy this person's own face, hair, proportions, costume and identifying details without copying the pose, crop, background, lighting, or drawing style.")
        }
        if let secondaryCharacter {
            let facts = characterFacts(secondaryCharacter)
            let prefix = secondaryCharacter.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !facts.isEmpty { instructions.append("\(prefix.isEmpty ? "Second character" : prefix) continuity: \(facts.joined(separator: "; ")).") }
        }
        if let number = references.styleImageNumber {
            instructions.append("IMAGE \(number) is the authoritative STYLE reference only. Match its line weight and variation, shape simplification, eye and facial rendering conventions, flat color relationships, cel-shadow shapes, texture restraint, and detail density. Do not copy its people, objects, pose, or composition.")
        }

        let notes = style.dimensions
            .map(\.notes)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !notes.isEmpty { instructions.append("Project drawing rules: \(notes.joined(separator: "; ")).") }
        if let profile = style.profile { instructions.append(profile.promptFragment) }

        instructions += [
            "Render the \(layerKind.rawValue) as production-ready 2D animation artwork. Preserve deliberate line imperfections and economical cel detail. Avoid generic AI-anime styling, 3D or semi-3D volume, plastic skin, glossy eyes, airbrushed gradients, bloom, excessive rim light, bokeh, texture noise, hyper-detailed hair, and decorative detail absent from the style reference.",
            "User direction: \(direction.trimmingCharacters(in: .whitespacesAndNewlines))"
        ]
        return instructions.joined(separator: " ")
    }

    private func characterFacts(_ character: CharacterBible) -> [String] {
        var values = character.identityNotes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        values += [character.appearance.hair, character.appearance.face, character.appearance.body]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return values
    }
}
