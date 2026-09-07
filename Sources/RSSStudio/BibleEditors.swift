import RSSCore
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct CharacterBibleEditor: View {
    @Binding var character: CharacterBible
    @Binding var assets: [String: Data]
    @State private var importError: String?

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
                Button("Add Reference Image", systemImage: "photo.badge.plus") {
                    importReference()
                }
                .buttonStyle(.borderedProminent)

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
        .alert("Couldn’t Add Reference", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "Unknown error")
        }
    }

    private func importReference() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a clear reference image for \(character.name)."
        panel.prompt = "Add Reference"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let storedName = "\(UUID().uuidString)-\(url.lastPathComponent)"
            assets[storedName] = try Data(contentsOf: url)
            let asset = AssetReference(
                name: url.deletingPathExtension().lastPathComponent,
                relativePath: "Assets/\(storedName)"
            )
            character.references.append(BibleReference(
                asset: asset,
                role: .fullBody,
                approval: .approved
            ))
        } catch {
            importError = error.localizedDescription
        }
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
    @Binding var assets: [String: Data]
    @State private var importError: String?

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
        .alert("Couldn’t Add Style Reference", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK") { importError = nil }
        } message: { Text(importError ?? "Unknown error") }
    }

    private func dimension(_ title: String, _ value: Binding<StyleDimension>) -> some View {
        Section(title) {
            TextEditor(text: value.notes).frame(minHeight: 55)
            ForEach(value.wrappedValue.references) { reference in
                HStack {
                    Label(reference.asset.name, systemImage: "photo")
                    Spacer()
                    Text(reference.approval.rawValue.capitalized)
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Button("Add \(title) Reference", systemImage: "photo.badge.plus") {
                importReference(into: value, title: title)
            }
        }
    }

    private func importReference(into dimension: Binding<StyleDimension>, title: String) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose an approved \(title.lowercased()) reference."
        panel.prompt = "Add Style Reference"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let storedName = "\(UUID().uuidString)-\(url.lastPathComponent)"
            assets[storedName] = try Data(contentsOf: url)
            let asset = AssetReference(name: url.deletingPathExtension().lastPathComponent, relativePath: "Assets/\(storedName)")
            dimension.wrappedValue.references.append(BibleReference(asset: asset, role: .style, approval: .approved))
        } catch { importError = error.localizedDescription }
    }
}
