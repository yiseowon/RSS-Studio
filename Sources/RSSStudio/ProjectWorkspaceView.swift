import AppKit
import RSSCore
import SwiftUI

struct ProjectWorkspaceView: View {
    enum Category: String, CaseIterable { case characters = "캐릭터", locations = "장소", props = "소품", styles = "작화", media = "미디어" }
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
    @State private var hoveredItem: Selection?

    private var items: [Item] {
        let values: [Item]
        switch category {
        case .characters:
            values = project.characters.map { Item(id: .character($0.id), name: $0.name, source: $0.references.first?.asset, status: $0.references.contains { $0.approval == .approved } ? "승인된 레퍼런스" : "레퍼런스 필요") }
        case .locations:
            values = project.locations.map { Item(id: .location($0.id), name: $0.name, source: $0.references.first?.asset, status: $0.references.contains { $0.approval == .approved } ? "승인된 레퍼런스" : "레퍼런스 필요") }
        case .props:
            values = project.shots.flatMap { shot in shot.layers.filter { $0.kind == .prop }.map { Item(id: .prop(shot.id, $0.id), name: $0.name, source: $0.source, status: "\(shot.name)에서 사용") } }
        case .styles:
            values = [Item(id: .style, name: project.style.profile?.name ?? "기본 작화", source: project.style.dimensions.flatMap(\.references).first?.asset, status: "레퍼런스 \(project.style.dimensions.flatMap(\.references).count)개")]
        case .media:
            values = assets.keys.sorted().map { Item(id: .media($0), name: $0, source: .init(name: $0, relativePath: "Assets/\($0)"), status: "프로젝트 미디어") }
        }
        return values.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(Category.allCases, id: \.self, selection: $category) { Text($0.rawValue).tag($0) }
                Divider()
                Menu("추가", systemImage: "plus") {
                    Button("새 캐릭터") {
                        let value = CharacterBible(name: "새 캐릭터")
                        project.characters.append(value); category = .characters; selection = .character(value.id)
                    }
                    Button("새 장소") {
                        let value = LocationBible(name: "새 장소")
                        project.locations.append(value); category = .locations; selection = .location(value.id)
                    }
                    Button("첫 샷에 새 소품") {
                        guard !project.shots.isEmpty else { return }
                        let layer = Layer(name: "새 소품", kind: .prop)
                        project.shots[0].layers.append(layer); category = .props; selection = .prop(project.shots[0].id, layer.id)
                    }.disabled(project.shots.isEmpty)
                    Button("프로젝트 작화 편집") { category = .styles; selection = .style }
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minWidth: 190, idealWidth: 230, maxWidth: 280, maxHeight: .infinity)
        
            VStack(spacing: 0) {
                HStack {
                    Text(category.rawValue).font(.system(size: 12, weight: .semibold))
                    TextField("검색", text: $query).textFieldStyle(.roundedBorder)
                    Toggle("목록", isOn: $listMode).toggleStyle(.button)
                }.padding(10)
                Divider()
                ScrollView {
                    LazyVGrid(columns: listMode ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 170))], spacing: 8) {
                        ForEach(items) { item in
                            Button { selection = item.id } label: { assetCell(item) }
                                .buttonStyle(.plain)
                                .offset(y: hoveredItem == item.id ? -2 : 0)
                                .animation(.easeOut(duration: 0.14), value: hoveredItem)
                                .onHover { hoveredItem = $0 ? item.id : nil }
                        }
                    }.padding(10)
                    if items.isEmpty { Text("\(category.rawValue) 항목이 없습니다. 추가 버튼을 눌러 시작하세요.").foregroundStyle(.secondary).padding() }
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
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 9)
                .fill(selection == item.id ? StudioTheme.raisedPanel : hoveredItem == item.id ? StudioTheme.raisedPanel.opacity(0.78) : StudioTheme.panel)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .stroke(selection == item.id ? AnyShapeStyle(StudioTheme.prism) : AnyShapeStyle(Color.white.opacity(hoveredItem == item.id ? 0.12 : 0.04)), lineWidth: selection == item.id ? 1.5 : 1)
        }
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
                    TextField("이름", text: $project.shots[shot].layers[layer].name)
                    Text("이 소품은 \(project.shots[shot].name)의 레이어입니다. 이미지와 애니메이션 도구는 샷 탭에 있습니다.").font(.caption).foregroundStyle(.secondary)
                }
            }
        case .media(let name):
            VStack {
                Text(name).font(.caption).textSelection(.enabled)
                if let data = assets[name], let image = NSImage(data: data) { Image(nsImage: image).resizable().scaledToFit() }
            }.padding(12)
        case nil:
            ContentUnavailableView("선택한 에셋 없음", systemImage: "photo.on.rectangle", description: Text("레퍼런스를 확인할 에셋을 선택하세요."))
        }
    }
}
