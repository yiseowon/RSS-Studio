import AppKit
import RSSCore
import SwiftUI

struct BoardWorkspace: View {
    @Binding var project: RSSProject
    @Binding var assets: [String: Data]
    @Binding var selection: SidebarSelection?
    let addShot: () -> Void
    let duplicateShot: (UUID) -> Void
    let deleteShot: (UUID) -> Void
    let openShot: () -> Void

    private var selectedIndex: Int? {
        guard case .shot(let id) = selection else { return project.shots.indices.first }
        return project.shots.firstIndex { $0.id == id }
    }

    var body: some View {
        HSplitView {
            List(selection: $selection) {
                Section("SHOTS") {
                    ForEach(project.shots) { shot in
                        Label(shot.name, systemImage: "film.stack")
                            .tag(SidebarSelection.shot(shot.id))
                            .contextMenu {
                                Button("Duplicate Shot") { duplicateShot(shot.id) }
                                Button("Delete Shot", role: .destructive) { deleteShot(shot.id) }.disabled(project.shots.count <= 1)
                            }
                    }
                }
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .bottom) { Button("Add Shot", systemImage: "plus", action: addShot).padding(10) }
            .frame(minWidth: 190, idealWidth: 220, maxWidth: 280)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 320), spacing: 14)], spacing: 14) {
                    ForEach(Array(project.shots.enumerated()), id: \.element.id) { index, shot in
                        Button {
                            selection = .shot(shot.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack {
                                    Color.black
                                    if let image = thumbnail(for: shot) {
                                        Image(nsImage: image).resizable().scaledToFit()
                                    } else {
                                        Image(systemName: "photo").font(.largeTitle).foregroundStyle(.tertiary)
                                    }
                                }
                                .aspectRatio(Double(project.canvas.width) / Double(project.canvas.height), contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                HStack {
                                    Text(String(format: "%02d", index + 1)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    Text(shot.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Spacer()
                                    Text(String(format: "%.1fs", Double(shot.frameCount) / project.frameRate.value)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(9)
                            .background(selection == .shot(shot.id) ? Color.accentColor.opacity(0.16) : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 3))
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(selection == .shot(shot.id) ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selection == .shot(shot.id) ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture(count: 2).onEnded { selection = .shot(shot.id); openShot() })
                        .draggable(shot.id.uuidString)
                        .dropDestination(for: String.self) { values, _ in
                            guard let value = values.first, let sourceID = UUID(uuidString: value), sourceID != shot.id,
                                  let source = project.shots.firstIndex(where: { $0.id == sourceID }) else { return false }
                            let moved = project.shots.remove(at: source)
                            let target = project.shots.firstIndex(where: { $0.id == shot.id }) ?? project.shots.count
                            project.shots.insert(moved, at: target)
                            return true
                        }
                    }
                }
                .padding(18)
            }
            .frame(minWidth: 500)

            if let index = selectedIndex {
                Form {
                    Section("SHOT DETAILS") {
                        TextField("Name", text: $project.shots[index].name)
                        Stepper("Duration: \(Double(project.shots[index].frameCount) / project.frameRate.value, specifier: "%.1f")s", value: Binding(get: { Int((Double(project.shots[index].frameCount) / project.frameRate.value).rounded()) }, set: { project.shots[index].resize(to: Int(Double($0) * project.frameRate.value)) }), in: 2...10)
                        LabeledContent("Total Frames", value: "\(project.shots[index].frameCount)")
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Director Notes").font(.caption).foregroundStyle(.secondary)
                            TextEditor(text: $project.shots[index].motionPrompt)
                                .font(.body)
                                .frame(minHeight: 120, idealHeight: 160)
                                .padding(6)
                                .background(Color(nsColor: .textBackgroundColor))
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(nsColor: .separatorColor)))
                                .accessibilityLabel("Director Notes")
                        }
                    }
                    Section("CAST / LOCATION") {
                        Menu("Add Character") {
                            ForEach(project.characters) { character in
                                Button(character.name) {
                                    let source = character.references.first { $0.approval == .approved }?.asset
                                    project.shots[index].layers.insert(Layer(name: character.name, kind: .character, source: source, lockPolicy: .identity, bibleID: character.id), at: 0)
                                }
                            }
                        }.disabled(project.characters.isEmpty)
                        Menu("Add Location") {
                            ForEach(project.locations) { location in
                                Button(location.name) {
                                    let source = location.references.first { $0.approval == .approved }?.asset
                                    project.shots[index].layers.append(Layer(name: location.name, kind: .background, source: source, lockPolicy: .style, bibleID: location.id))
                                }
                            }
                        }.disabled(project.locations.isEmpty)
                        ForEach(project.shots[index].layers) { layer in
                            Label(layer.name, systemImage: layer.source == nil ? "exclamationmark.circle" : "checkmark.circle")
                                .help(layer.source == nil ? "No image reference assigned" : "Image reference assigned")
                        }
                    }
                    Section {
                        Button("Open in Shot Workspace", systemImage: "viewfinder", action: openShot)
                            .buttonStyle(.borderedProminent)
                    }
                }
                .formStyle(.grouped)
                .frame(minWidth: 280, idealWidth: 330, maxWidth: 420)
            }
        }
    }

    private func thumbnail(for shot: Shot) -> NSImage? {
        guard let path = shot.layers.first(where: { $0.isVisible && $0.source != nil })?.source?.relativePath else { return nil }
        return assets[URL(filePath: path).lastPathComponent].flatMap(NSImage.init(data:))
    }
}
