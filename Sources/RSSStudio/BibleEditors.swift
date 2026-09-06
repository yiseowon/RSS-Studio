import RSSCore
import SwiftUI

struct CharacterBibleEditor: View {
    @Binding var character: CharacterBible

    var body: some View {
        Form {
            TextField("Name", text: $character.name)
            Section("Description") {
                TextEditor(text: $character.description).frame(minHeight: 80)
            }
            Section("Identity Rules") {
                ForEach(character.identityNotes.indices, id: \.self) { index in
                    TextField("Rule", text: $character.identityNotes[index])
                }
                Button("Add Identity Rule", systemImage: "plus") { character.identityNotes.append("") }
            }
            Section("Appearance") {
                TextField("Hair", text: $character.appearance.hair)
                TextField("Face", text: $character.appearance.face)
                TextField("Body", text: $character.appearance.body)
            }
            Section("References") {
                ForEach($character.references) { $reference in
                    HStack {
                        Text(reference.asset.name)
                        Spacer()
                        Picker("Role", selection: $reference.role) {
                            ForEach(ReferenceRole.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Approval", selection: $reference.approval) {
                            ForEach(ReferenceApproval.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(character.name)
    }
}

struct LocationBibleEditor: View {
    @Binding var location: LocationBible

    var body: some View {
        Form {
            TextField("Name", text: $location.name)
            Section("Description") {
                TextEditor(text: $location.description).frame(minHeight: 100)
            }
            Section("References") {
                ForEach($location.references) { $reference in
                    HStack {
                        Text(reference.asset.name)
                        Spacer()
                        Picker("Approval", selection: $reference.approval) {
                            ForEach(ReferenceApproval.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(location.name)
    }
}

struct StyleBibleEditor: View {
    @Binding var style: StyleBible

    var body: some View {
        Form {
            dimension("Character Design", $style.characterDesign)
            dimension("Line Art", $style.lineArt)
            dimension("Coloring", $style.coloring)
            dimension("Shading", $style.shading)
            dimension("Background Art", $style.backgroundArt)
            dimension("Lighting", $style.lighting)
            dimension("Motion", $style.motion)
            dimension("Photography / Composite", $style.compositing)
        }
        .formStyle(.grouped)
        .navigationTitle("Style Bible")
    }

    private func dimension(_ title: String, _ value: Binding<StyleDimension>) -> some View {
        Section(title) { TextEditor(text: value.notes).frame(minHeight: 55) }
    }
}
