import RSSCore
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct CharacterBibleEditor: View {
    @Binding var character: CharacterBible
    @Binding var assets: [String: Data]

    var body: some View {
        Form {
            VStack(alignment: .leading, spacing: 6) {
                Text("캐릭터 이름").font(.caption).foregroundStyle(.secondary)
                TextField("캐릭터 이름 입력", text: $character.name)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("캐릭터 이름")
                    .help("클릭해 캐릭터 이름 변경")
            }
            DisclosureGroup("레퍼런스 준비 상태") {
                ForEach([ReferenceRole.front, .threeQuarter, .side, .back, .fullBody, .expression, .costume], id: \.self) { role in
                    let ready = character.references.contains { $0.role == role && $0.approval == .approved }
                    LabeledContent(role.displayName) {
                        Label(ready ? "준비됨" : "없음", systemImage: ready ? "checkmark.circle" : "circle.dashed")
                            .foregroundStyle(ready ? .primary : .secondary)
                    }
                }
            }
            Section("설명") {
                TextEditor(text: $character.description).frame(minHeight: 80)
            }
            Section("인물 고정 규칙") {
                ForEach(character.identityNotes.indices, id: \.self) { index in
                    HStack {
                        TextField("규칙", text: $character.identityNotes[index])
                        Button("규칙 제거", systemImage: "minus.circle") { character.identityNotes.remove(at: index) }
                            .labelStyle(.iconOnly).help("이 규칙 제거")
                    }
                }
                Button("고정 규칙 추가", systemImage: "plus") { character.identityNotes.append("") }
            }
            Section("외형") {
                TextField("머리", text: $character.appearance.hair)
                TextField("얼굴", text: $character.appearance.face)
                TextField("체형", text: $character.appearance.body)
            }
            Section("레퍼런스") {
                ReferenceBrowser(references: $character.references, assets: $assets, defaultRole: .fullBody)
            }

        }
        .formStyle(.grouped)
        .navigationTitle(character.name)
    }

}

struct LocationBibleEditor: View {
    @Binding var location: LocationBible
    @Binding var assets: [String: Data]

    var body: some View {
        Form {
            TextField("장소 이름", text: $location.name)
                .textFieldStyle(.roundedBorder)
            Section("설명") {
                TextEditor(text: $location.description).frame(minHeight: 100)
            }
            Section("레퍼런스") {
                ReferenceBrowser(references: $location.references, assets: $assets, defaultRole: .environment)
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
            Section("작화 연구실") {
                Text("완성 프레임이나 디자인 레퍼런스를 추가하세요. 색상, 선 밀도, 채도와 명암 범위를 로컬에서 분석합니다.")
                    .font(.callout).foregroundStyle(.secondary)
                Text("분석 결과는 생성 모델의 작화 안내로 사용됩니다. 생성된 그림을 레퍼런스와 비교해 검토하세요.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("작화 레퍼런스 추가", systemImage: "photo.stack") { importAndClassifyReferences() }
                        .buttonStyle(PrismProminentButtonStyle())
                    Button("색상과 선 분석", systemImage: "eyedropper.halffull") { analyzeStyle() }
                        .disabled(style.dimensions.flatMap(\.references).isEmpty)
                }
                if let profile = style.profile {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(profile.name).font(.headline)
                            Spacer()
                            Text("레퍼런스 \(profile.referenceCount)개").font(.caption).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 5) {
                            ForEach(profile.palette, id: \.self) { hex in
                                Circle().fill(color(hex)).frame(width: 24, height: 24)
                                    .overlay(Circle().stroke(.white.opacity(0.25)))
                                    .help(hex)
                            }
                        }
                        Text(profile.descriptors.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
                }
            }
            dimension("캐릭터 디자인", $style.characterDesign)
            dimension("선화", $style.lineArt)
            dimension("채색", $style.coloring)
            dimension("명암", $style.shading)
            dimension("배경 미술", $style.backgroundArt)
            dimension("조명", $style.lighting)
            dimension("움직임", $style.motion)
            dimension("촬영 / 합성", $style.compositing)
        }
        .formStyle(.grouped)
        .navigationTitle("스타일 바이블")
        .alert("작화 레퍼런스를 추가할 수 없습니다", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("확인") { importError = nil }
        } message: { Text(importError ?? "알 수 없는 오류") }
    }

    private func dimension(_ title: String, _ value: Binding<StyleDimension>) -> some View {
        DisclosureGroup(title) {
            TextEditor(text: value.notes).frame(minHeight: 55)
            ReferenceBrowser(references: value.references, assets: $assets, defaultRole: .style)
        }
    }

    private func importAndClassifyReferences() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "프로젝트 작화에 사용할 애니메이션 프레임이나 디자인 레퍼런스를 선택하세요."
        panel.prompt = "레퍼런스 추가"
        guard panel.runModal() == .OK else { return }
        do {
            for url in panel.urls {
                let data = try Data(contentsOf: url)
                let storedName = "\(UUID().uuidString)-\(url.lastPathComponent)"
                assets[storedName] = data
                let asset = AssetReference(name: url.deletingPathExtension().lastPathComponent, relativePath: "Assets/\(storedName)")
                let reference = BibleReference(asset: asset, role: .style, approval: .approved, notes: "Grouped by image aspect ratio; review the category.")
                let image = NSBitmapImageRep(data: data)
                let ratio = image.map { Double($0.pixelsWide) / Double(max($0.pixelsHigh, 1)) } ?? 1
                if ratio > 1.35 { style.backgroundArt.references.append(reference) }
                else if ratio < 0.82 { style.characterDesign.references.append(reference) }
                else { style.coloring.references.append(reference) }
            }
            analyzeStyle()
        } catch { importError = error.localizedDescription }
    }

    private func analyzeStyle() {
        do {
            let references = style.dimensions.flatMap(\.references).filter { $0.approval == .approved }
            let data = references.compactMap { assets[URL(filePath: $0.asset.relativePath).lastPathComponent] }
            style.profile = try StyleAnalyzer().analyze(data)
        } catch { importError = error.localizedDescription }
    }

    private func color(_ hex: String) -> Color {
        let value = UInt64(hex.dropFirst(), radix: 16) ?? 0
        return Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
}
