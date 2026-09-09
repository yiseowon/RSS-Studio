import AppKit
import RSSCore
import SwiftUI
import UniformTypeIdentifiers

extension LockPolicy {
    var displayName: String {
        switch self {
        case .hardPixel: "픽셀 고정"
        case .layer: "레이어"
        case .structure: "구조"
        case .identity: "인물"
        case .style: "작화"
        case .free: "자유"
        }
    }
}

extension ReferenceRole {
    var displayName: String {
        switch self {
        case .front: "정면"
        case .side: "측면"
        case .back: "후면"
        case .threeQuarter: "사선"
        case .fullBody: "전신"
        case .expression: "표정"
        case .face: "얼굴"
        case .costume: "의상"
        case .color: "색상"
        case .environment: "환경"
        case .style: "작화"
        case .other: "기타"
        }
    }
}

extension ReferenceApproval {
    var displayName: String {
        switch self {
        case .generated: "생성됨"
        case .approved: "승인"
        case .rejected: "거절"
        }
    }
}

extension LayerKind {
    var displayName: String {
        switch self {
        case .character: "캐릭터"
        case .background: "배경"
        case .prop: "소품"
        case .effect: "효과"
        case .adjustment: "조정"
        }
    }
}

struct ReferenceBrowser: View {
    @Binding var references: [BibleReference]
    @Binding var assets: [String: Data]
    var defaultRole: ReferenceRole = .other
    @State private var approval: ReferenceApproval?
    @State private var query = ""
    @State private var listMode = false
    @State private var preview: AssetReference?
    @State private var error: String?

    private var visible: [BibleReference] {
        references.filter { (approval == nil || $0.approval == approval) && (query.isEmpty || $0.asset.name.localizedCaseInsensitiveContains(query)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button("레퍼런스 추가", systemImage: "photo.badge.plus", action: importImages)
                Spacer()
                Toggle("목록", isOn: $listMode).toggleStyle(.button).help("격자와 목록 보기 전환")
            }
            HStack {
                TextField("레퍼런스 검색", text: $query).textFieldStyle(.roundedBorder)
                Picker("필터", selection: $approval) {
                    Text("전체").tag(ReferenceApproval?.none)
                    ForEach(ReferenceApproval.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
                }.labelsHidden().frame(width: 115)
            }
            if visible.isEmpty {
                Text(references.isEmpty ? "레퍼런스가 없습니다. 일관성을 높일 이미지를 추가하세요." : "일치하는 레퍼런스가 없습니다.")
                    .font(.caption).foregroundStyle(.secondary).padding(.vertical, 12)
            }
            LazyVGrid(columns: listMode ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 160), spacing: 8)], spacing: 8) {
                ForEach(visible) { reference in
                    referenceCell(reference)
                }
            }
        }
        .controlSize(.small)
        .sheet(item: $preview) { asset in
            VStack(spacing: 8) {
                Text(asset.name).font(.headline)
                if let image = image(asset) { Image(nsImage: image).resizable().scaledToFit() }
                Button("완료") { preview = nil }.keyboardShortcut(.cancelAction)
            }.padding(16).frame(minWidth: 500, idealWidth: 720, minHeight: 450, idealHeight: 700)
        }
        .alert("레퍼런스를 추가할 수 없습니다", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("확인") { error = nil }
        } message: { Text(error ?? "") }
    }

    private func referenceCell(_ reference: BibleReference) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { preview = reference.asset } label: {
                Group {
                    if let image = image(reference.asset) { Image(nsImage: image).resizable().scaledToFit() }
                    else { Image(systemName: "photo").foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity)
                .frame(height: listMode ? 64 : 140)
                .background(Color.black.opacity(0.3))
            }.buttonStyle(.plain).help("\(reference.asset.name) 미리 보기")
            Text(reference.asset.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
            Picker("용도", selection: binding(reference).role) {
                ForEach(ReferenceRole.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Picker("승인", selection: binding(reference).approval) {
                ForEach(ReferenceApproval.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Button("레퍼런스 제거", systemImage: "trash", role: .destructive) {
                references.removeAll { $0.id == reference.id }
            }.buttonStyle(.borderless)
        }
        .padding(8)
        .background(StudioTheme.panel)
    }

    private func image(_ asset: AssetReference) -> NSImage? {
        assets[URL(filePath: asset.relativePath).lastPathComponent].flatMap(NSImage.init(data:))
    }

    private func binding(_ reference: BibleReference) -> Binding<BibleReference> {
        Binding(get: { references.first { $0.id == reference.id } ?? reference }, set: { value in
            if let index = references.firstIndex(where: { $0.id == reference.id }) { references[index] = value }
        })
    }

    private func importImages() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = "레퍼런스 추가"
        guard panel.runModal() == .OK else { return }
        do {
            for url in panel.urls {
                let data = try Data(contentsOf: url)
                guard NSImage(data: data) != nil else { throw CocoaError(.fileReadCorruptFile) }
                let name = "\(UUID())-\(url.lastPathComponent)"
                assets[name] = data
                references.append(BibleReference(asset: .init(name: url.deletingPathExtension().lastPathComponent, relativePath: "Assets/\(name)"), role: defaultRole, approval: .approved))
            }
        } catch { self.error = error.localizedDescription }
    }
}
