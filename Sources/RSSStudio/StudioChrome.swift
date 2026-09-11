import AppKit
import SwiftUI

enum ProductionWorkspace: String, CaseIterable {
    case project = "프로젝트", board = "보드", shot = "샷", edit = "편집", review = "검토", train = "학습", deliver = "출력"
}

enum StudioTheme {
    static let background = Color(red: 0.067, green: 0.075, blue: 0.082)
    static let panel = Color(red: 0.090, green: 0.098, blue: 0.110)
    static let raisedPanel = Color(red: 0.118, green: 0.125, blue: 0.142)
    static let separator = Color(red: 0.169, green: 0.184, blue: 0.204)
    static let accent = Color(red: 0.31, green: 0.68, blue: 0.98)
    static let ice = Color(red: 0.68, green: 0.88, blue: 1.0)
    static let highlight = Color(red: 0.94, green: 0.98, blue: 1.0)
    static let deepBlue = Color(red: 0.18, green: 0.48, blue: 0.92)
    static let prism = LinearGradient(colors: [highlight, ice, accent, deepBlue], startPoint: .leading, endPoint: .trailing)
    static let prismSubtle = LinearGradient(
        colors: [highlight.opacity(0.11), ice.opacity(0.14), accent.opacity(0.10)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct StudioTaskProgress: Equatable {
    let title: String
    let detail: String
    let startedAt: Date
    let expectedSeconds: TimeInterval
    var fraction: Double? = nil
}

struct StudioActivityEntry: Identifiable {
    let id = UUID()
    let task: StudioTaskProgress
    let outcome: String
}

private struct WorkspaceSelectionKey: FocusedValueKey { typealias Value = Binding<ProductionWorkspace> }
extension FocusedValues {
    var workspaceSelection: Binding<ProductionWorkspace>? {
        get { self[WorkspaceSelectionKey.self] }
        set { self[WorkspaceSelectionKey.self] = newValue }
    }
}

struct WorkspaceCommands: Commands {
    @FocusedBinding(\.workspaceSelection) private var workspace
    var body: some Commands {
        CommandGroup(replacing: .saveItem) {
            Button("저장") { saveCurrentDocument() }
                .keyboardShortcut("s", modifiers: .command)
            Button("다른 이름으로 저장…") {
                NSApp.sendAction(#selector(NSDocument.saveAs(_:)), to: nil, from: nil)
            }
            .keyboardShortcut("S", modifiers: [.command, .shift])
        }
        CommandMenu("작업 공간") {
            ForEach(ProductionWorkspace.allCases, id: \.self) { item in
                Button(item.rawValue) { workspace = item }.disabled(workspace == nil)
            }
        }
    }
}

struct StudioWorkspaceBar: View {
    let projectName: String
    @Binding var workspace: ProductionWorkspace
    let activeTask: StudioTaskProgress?
    let history: [StudioActivityEntry]
    let showSettings: () -> Void
    let cancel: () -> Void
    @State private var showsActivity = false

    var body: some View {
        HStack(spacing: 12) {
            Menu {
                Button("프로젝트 설정…", action: showSettings)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "r.square.fill").foregroundStyle(StudioTheme.prism)
                    Text(projectName).lineLimit(1)
                }
                .font(.system(size: 12, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 220, alignment: .leading)
            Spacer(minLength: 0)
            Button { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) } label: { Image(systemName: "arrow.uturn.backward") }
                .help("실행 취소 · Command-Z").accessibilityLabel("실행 취소")
            Button { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) } label: { Image(systemName: "arrow.uturn.forward") }
                .help("다시 실행 · Shift-Command-Z").accessibilityLabel("다시 실행")
            Button(action: saveCurrentDocument) { Image(systemName: "square.and.arrow.down") }
                .help("프로젝트 저장 · Command-S").accessibilityLabel("프로젝트 저장")
            Button { showsActivity.toggle() } label: {
                Label(activeTask == nil ? "작업" : "작업 (1)", systemImage: "waveform.path")
            }
            .help("백그라운드 작업 보기")
            .popover(isPresented: $showsActivity, arrowEdge: .bottom) {
                StudioActivityView(activeTask: activeTask, history: history, cancel: cancel)
            }
        }
        .buttonStyle(.borderless)
        .font(.system(size: 12))
        .padding(.horizontal, 12)
        .frame(height: 44)
        .fixedSize(horizontal: false, vertical: true)
        .background(StudioTheme.panel)
        .overlay(alignment: .top) { StudioTheme.prism.opacity(0.55).frame(height: 1) }
        .overlay(alignment: .center) {
            HStack(spacing: 2) {
                ForEach(ProductionWorkspace.allCases, id: \.self) { item in
                    WorkspaceTabButton(item: item, isSelected: workspace == item) { workspace = item }
                }
            }
        }
    }
}

@MainActor private func saveCurrentDocument() {
    if let document = NSDocumentController.shared.currentDocument {
        document.save(nil)
    } else {
        NSApp.sendAction(#selector(NSDocument.save(_:)), to: nil, from: nil)
    }
}

private struct WorkspaceTabButton: View {
    let item: ProductionWorkspace
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(item.rawValue)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .lineLimit(1)
                .frame(width: 78, height: 42)
                .background(isSelected ? AnyShapeStyle(StudioTheme.prismSubtle) : AnyShapeStyle(Color.white.opacity(isHovering ? 0.055 : 0)))
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if isSelected { StudioTheme.prism.frame(height: 2) }
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? .primary : isHovering ? .primary : .secondary)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .onHover { isHovering = $0 }
        .help("\(item.rawValue) 열기")
    }
}

struct StudioActivityView: View {
    let activeTask: StudioTaskProgress?
    let history: [StudioActivityEntry]
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("작업 현황").font(.headline)
            if let task = activeTask {
                Text(task.title).font(.callout.weight(.medium))
                Text(task.detail).font(.caption).foregroundStyle(.secondary)
                if let fraction = task.fraction { ProgressView(value: fraction) } else { ProgressView() }
                HStack {
                    Text("진행 중").font(.caption)
                    Spacer()
                    Button("취소", action: cancel)
                }
                Divider()
            }
            if activeTask == nil && history.isEmpty {
                Text("현재 작업이 없습니다.").foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(history.reversed()) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.task.title).font(.callout)
                            Text(entry.outcome).font(.caption).foregroundStyle(.secondary)
                        }
                        Divider()
                    }
                }
            }.frame(maxHeight: 240)
        }
        .padding(16)
        .frame(width: 340)
    }
}

struct StudioStatusBar: View {
    let activeTask: StudioTaskProgress?
    let status: String
    let cancel: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            if let task = activeTask {
                if let fraction = task.fraction {
                    ProgressView(value: fraction).frame(width: 110)
                } else { ProgressView().controlSize(.mini) }
                Text("\(task.title) · \(task.detail)").lineLimit(1)
                Text(task.startedAt, style: .timer).monospacedDigit()
                Button("취소", action: cancel).buttonStyle(.borderless)
            } else {
                Text(status).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: 26)
        .background(StudioTheme.panel)
    }
}

struct PrismProminentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 30)
            .background(StudioTheme.prism.opacity(isEnabled ? 1 : 0.3), in: RoundedRectangle(cornerRadius: 7))
            .shadow(color: StudioTheme.deepBlue.opacity(configuration.isPressed ? 0.08 : 0.22), radius: configuration.isPressed ? 2 : 8, y: 3)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
