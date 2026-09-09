import AppKit
import RSSCore
import SwiftUI

@MainActor enum LayerCommands {
    static func importImage(into shot: inout Shot, assets: inout [String: Data]) throws -> UUID? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let data = try Data(contentsOf: url)
        guard NSImage(data: data) != nil else { throw CocoaError(.fileReadCorruptFile) }
        let name = "\(UUID())-\(url.lastPathComponent)"
        assets[name] = data
        let layer = Layer(name: url.deletingPathExtension().lastPathComponent, kind: .character, source: .init(name: url.deletingPathExtension().lastPathComponent, relativePath: "Assets/\(name)"), lockPolicy: .identity)
        shot.layers.insert(layer, at: 0)
        return layer.id
    }

    static func addLayer(to shot: inout Shot, kind: LayerKind = .character) -> UUID {
        let layer = Layer(name: "레이어 \(shot.layers.count + 1)", kind: kind)
        shot.layers.insert(layer, at: 0)
        return layer.id
    }
}

struct ShotContentSidebar: View {
    @Binding var shot: Shot
    @Binding var assets: [String: Data]
    @Binding var selectedLayerID: UUID?
    let references: [BibleReference]
    @State private var showsReferences = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker("샷 콘텐츠", selection: $showsReferences) {
                Text("레이어").tag(false)
                Text("레퍼런스").tag(true)
            }.pickerStyle(.segmented).padding(8)
            if showsReferences {
                List(references) { reference in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(reference.asset.name).font(.caption)
                        Text(reference.approval.displayName).font(.caption2).foregroundStyle(.secondary)
                        Button("레이어로 추가") {
                            let layer = Layer(name: reference.asset.name, kind: reference.role == .environment ? .background : .character, source: reference.asset, lockPolicy: .identity)
                            shot.layers.insert(layer, at: 0); selectedLayerID = layer.id
                        }
                    }
                }
            } else {
                List(selection: $selectedLayerID) {
                    ForEach($shot.layers) { $layer in
                        HStack(spacing: 7) {
                            Button { layer.isVisible.toggle() } label: { Image(systemName: layer.isVisible ? "eye" : "eye.slash") }
                                .buttonStyle(.plain).help(layer.isVisible ? "레이어 숨기기" : "레이어 보이기")
                            Text(layer.name).font(.system(size: 12)).lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: layer.lockPolicy == .free ? "lock.open" : "lock").font(.caption2).help(layer.lockPolicy.displayName)
                        }.tag(layer.id)
                        .contextMenu {
                            Button("레이어 복제") { selectedLayerID = shot.duplicateLayer(layer.id) }
                            Button("이 레이어만 보기") { for index in shot.layers.indices { shot.layers[index].isVisible = shot.layers[index].id == layer.id } }
                            Button("모든 레이어 보기") { for index in shot.layers.indices { shot.layers[index].isVisible = true } }
                            Button("레이어 삭제", role: .destructive) {
                                shot.removeLayer(layer.id)
                                if selectedLayerID == layer.id { selectedLayerID = nil }
                            }
                        }
                    }.onMove { shot.layers.move(fromOffsets: $0, toOffset: $1) }
                }
            }
            Divider()
            Menu("레이어 추가", systemImage: "plus") {
                Button("이미지 가져오기") {
                    do { if let id = try LayerCommands.importImage(into: &shot, assets: &assets) { selectedLayerID = id } }
                    catch { self.error = error.localizedDescription }
                }
                Button("빈 레이어 추가") { selectedLayerID = LayerCommands.addLayer(to: &shot) }
                Button("조정 레이어 추가") { selectedLayerID = LayerCommands.addLayer(to: &shot, kind: .adjustment) }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
        }
        .alert("이미지를 가져올 수 없습니다", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("확인") { error = nil }
        } message: { Text(error ?? "") }
    }
}
