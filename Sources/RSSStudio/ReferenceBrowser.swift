import AppKit
import RSSCore
import SwiftUI
import UniformTypeIdentifiers

extension LockPolicy {
    var displayName: String {
        switch self {
        case .hardPixel: "Exact Pixels"
        case .layer: "Layer"
        case .structure: "Structure"
        case .identity: "Identity"
        case .style: "Style"
        case .free: "Free"
        }
    }
}

extension ReferenceRole {
    var displayName: String {
        switch self {
        case .threeQuarter: "Three Quarter"
        case .fullBody: "Full Body"
        default: rawValue.capitalized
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
                Button("Add Reference", systemImage: "photo.badge.plus", action: importImages)
                Spacer()
                Toggle("List", isOn: $listMode).toggleStyle(.button).help("Switch reference grid and list")
            }
            HStack {
                TextField("Search references", text: $query).textFieldStyle(.roundedBorder)
                Picker("Filter", selection: $approval) {
                    Text("All").tag(ReferenceApproval?.none)
                    ForEach(ReferenceApproval.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(Optional($0)) }
                }.labelsHidden().frame(width: 115)
            }
            if visible.isEmpty {
                Text(references.isEmpty ? "No References — add reference images for better consistency." : "No matching references.")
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
                Button("Done") { preview = nil }.keyboardShortcut(.cancelAction)
            }.padding(16).frame(minWidth: 500, idealWidth: 720, minHeight: 450, idealHeight: 700)
        }
        .alert("Couldn’t Add Reference", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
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
            }.buttonStyle(.plain).help("Preview \(reference.asset.name)")
            Text(reference.asset.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
            Picker("Role", selection: binding(reference).role) {
                ForEach(ReferenceRole.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Picker("Approval", selection: binding(reference).approval) {
                ForEach(ReferenceApproval.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            Button("Remove Reference", systemImage: "trash", role: .destructive) {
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
        panel.prompt = "Add Reference"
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
