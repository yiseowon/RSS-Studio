import AppKit
import SwiftUI

enum ProductionWorkspace: String, CaseIterable {
    case project = "PROJECT", board = "BOARD", shot = "SHOT", edit = "EDIT", review = "REVIEW", deliver = "DELIVER"
}

enum StudioTheme {
    static let background = Color(red: 0.067, green: 0.075, blue: 0.082)
    static let panel = Color(red: 0.090, green: 0.098, blue: 0.110)
    static let separator = Color(red: 0.169, green: 0.184, blue: 0.204)
    static let accent = Color(red: 0.47, green: 0.65, blue: 0.83)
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
        CommandMenu("Workspace") {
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
                Button("Project Settings…", action: showSettings)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "r.square.fill").foregroundStyle(StudioTheme.accent)
                    Text(projectName).lineLimit(1)
                }
                .font(.system(size: 12, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 220, alignment: .leading)
            Spacer(minLength: 0)
            Button { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) } label: { Image(systemName: "arrow.uturn.backward") }
                .help("Undo · Command-Z").accessibilityLabel("Undo")
            Button { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) } label: { Image(systemName: "arrow.uturn.forward") }
                .help("Redo · Shift-Command-Z").accessibilityLabel("Redo")
            Button { showsActivity.toggle() } label: {
                Label(activeTask == nil ? "Activity" : "Activity (1)", systemImage: "waveform.path")
            }
            .help("View background tasks")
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
        .overlay(alignment: .center) {
            HStack(spacing: 2) {
                ForEach(ProductionWorkspace.allCases, id: \.self) { item in
                    Button { workspace = item } label: {
                        Text(item.rawValue)
                            .font(.system(size: 11, weight: workspace == item ? .semibold : .medium))
                            .lineLimit(1)
                            .frame(width: 78, height: 42)
                            .background(workspace == item ? StudioTheme.accent.opacity(0.16) : Color.clear)
                            .contentShape(Rectangle())
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(workspace == item ? StudioTheme.accent : .clear).frame(height: 2)
                            }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(workspace == item ? .primary : .secondary)
                    .help("Open \(item.rawValue.capitalized)")
                }
            }
        }
    }
}

struct StudioActivityView: View {
    let activeTask: StudioTaskProgress?
    let history: [StudioActivityEntry]
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Activity").font(.headline)
            if let task = activeTask {
                Text(task.title).font(.callout.weight(.medium))
                Text(task.detail).font(.caption).foregroundStyle(.secondary)
                if let fraction = task.fraction { ProgressView(value: fraction) } else { ProgressView() }
                HStack {
                    Text("Running").font(.caption)
                    Spacer()
                    Button("Cancel", action: cancel)
                }
                Divider()
            }
            if activeTask == nil && history.isEmpty {
                Text("No tasks in this session.").foregroundStyle(.secondary)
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
                Button("Cancel", action: cancel).buttonStyle(.borderless)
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
