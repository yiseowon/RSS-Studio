import AppKit
import RSSCore
import SwiftUI

struct ProjectWorkspaceView: View {
    enum Category: String, CaseIterable { case characters = "Characters", locations = "Locations", props = "Props", styles = "Styles", media = "Media" }
    enum Selection: Hashable { case character(UUID), location(UUID), prop(UUID, UUID), style, media(String) }
    struct Item: Identifiable {
        let id: Selection
        let name: String
        let source: AssetReference?
        let status: String
    }
    @Binding var project: RSSProject
    @Binding var assets: [String: Data]
    @State private var category = Category.characters
    @State private var selection: Selection?
    @State private var query = ""
    @State private var listMode = false

    private var items: [Item] {
        let values: [Item]
        switch category {
        case .characters:
            values = project.characters.map { Item(id: .character($0.id), name: $0.name, source: $0.references.first?.asset, status: $0.references.contains { $0.approval == .approved } ? "Approved reference" : "Needs references") }
        case .locations:
            values = project.locations.map { Item(id: .location($0.id), name: $0.name, source: $0.references.first?.asset, status: $0.references.contains { $0.approval == .approved } ? "Approved reference" : "Needs references") }
        case .props:
            values = project.shots.flatMap { shot in shot.layers.filter { $0.kind == .prop }.map { Item(id: .prop(shot.id, $0.id), name: $0.name, source: $0.source, status: "Used in \(shot.name)") } }
        case .styles:
            values = [Item(id: .style, name: project.style.profile?.name ?? "Main Style", source: project.style.dimensions.flatMap(\.references).first?.asset, status: "\(project.style.dimensions.flatMap(\.references).count) references")]
        case .media:
            values = assets.keys.sorted().map { Item(id: .media($0), name: $0, source: .init(name: $0, relativePath: "Assets/\($0)"), status: "Project media") }
        }
        return values.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(Category.allCases, id: \.self, selection: $category) { Text($0.rawValue).tag($0) }
                Divider()
                Menu("Add", systemImage: "plus") {
                    Button("New Character") {
                        let value = CharacterBible(name: "New Character")
                        project.characters.append(value); category = .characters; selection = .character(value.id)
                    }
                    Button("New Location") {
                        let value = LocationBible(name: "New Location")
                        project.locations.append(value); category = .locations; selection = .location(value.id)
                    }
                    Button("New Prop in First Shot") {
                        guard !project.shots.isEmpty else { return }
                        let layer = Layer(name: "New Prop", kind: .prop)
                        project.shots[0].layers.append(layer); category = .props; selection = .prop(project.shots[0].id, layer.id)
                    }.disabled(project.shots.isEmpty)
                    Button("Edit Project Style") { category = .styles; selection = .style }
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minWidth: 190, idealWidth: 230, maxWidth: 280, maxHeight: .infinity)
        
            VStack(spacing: 0) {
                HStack {
                    Text(category.rawValue).font(.system(size: 12, weight: .semibold))
                    TextField("Search", text: $query).textFieldStyle(.roundedBorder)
                    Toggle("List", isOn: $listMode).toggleStyle(.button)
                }.padding(10)
                Divider()
                ScrollView {
                    LazyVGrid(columns: listMode ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 170))], spacing: 8) {
                        ForEach(items) { item in
                            Button { selection = item.id } label: { assetCell(item) }.buttonStyle(.plain)
                        }
                    }.padding(10)
                    if items.isEmpty { Text("No \(category.rawValue) — use Add to begin.").foregroundStyle(.secondary).padding() }
                }
            }.frame(minWidth: 300, idealWidth: 650, maxWidth: .infinity, maxHeight: .infinity)
        
            inspector.frame(minWidth: 330, idealWidth: 380, maxWidth: 550, maxHeight: .infinity)
        }
        .onChange(of: category) { _, _ in
            query = ""
            if !items.contains(where: { $0.id == selection }) { selection = items.first?.id }
        }
        .onAppear { selection = items.first?.id }
    }

    private func assetCell(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if let source = item.source, let data = assets[URL(filePath: source.relativePath).lastPathComponent], let image = NSImage(data: data) {
                    Image(nsImage: image).resizable().scaledToFit()
                } else { Image(systemName: "photo").foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity).frame(height: listMode ? 64 : 150).background(Color.black.opacity(0.2))
            Text(item.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
            Text(item.status).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
        }.padding(8).background(selection == item.id ? StudioTheme.accent.opacity(0.15) : StudioTheme.panel)
            .overlay(Rectangle().stroke(selection == item.id ? StudioTheme.accent : .clear))
    }

    @ViewBuilder private var inspector: some View {
        switch selection {
        case .character(let id):
            if let index = project.characters.firstIndex(where: { $0.id == id }) { CharacterBibleEditor(character: $project.characters[index], assets: $assets) }
        case .location(let id):
            if let index = project.locations.firstIndex(where: { $0.id == id }) { LocationBibleEditor(location: $project.locations[index], assets: $assets) }
        case .style:
            StyleBibleEditor(style: $project.style, assets: $assets)
        case .prop(let shotID, let layerID):
            if let shot = project.shots.firstIndex(where: { $0.id == shotID }), let layer = project.shots[shot].layers.firstIndex(where: { $0.id == layerID }) {
                Form {
                    TextField("Name", text: $project.shots[shot].layers[layer].name)
                    Text("This prop is a layer in \(project.shots[shot].name). Image and animation tools are in SHOT.").font(.caption).foregroundStyle(.secondary)
                }
            }
        case .media(let name):
            VStack {
                Text(name).font(.caption).textSelection(.enabled)
                if let data = assets[name], let image = NSImage(data: data) { Image(nsImage: image).resizable().scaledToFit() }
            }.padding(12)
        case nil:
            ContentUnavailableView("No Asset Selected", systemImage: "photo.on.rectangle", description: Text("Select an asset to inspect its references."))
        }
    }
}
