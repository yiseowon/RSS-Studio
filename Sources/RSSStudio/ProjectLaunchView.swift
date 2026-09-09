import AppKit
import RSSCore
import SwiftUI
import UniformTypeIdentifiers

struct ProjectLaunchView: View {
    @Environment(\.openDocument) private var openDocument
    @Environment(\.newDocument) private var newDocument
    @State private var window: NSWindow?
    @State private var showsNewProject = false
    @State private var projectName = "Untitled Anime"
    @State private var resolution = Canvas(width: 1920, height: 1080)
    @State private var frameRate = 24
    @State private var shotDuration = 4.0
    @State private var openError: String?
    @State private var recentRevision = 0

    private var recentProjects: [URL] {
        NSDocumentController.shared.recentDocumentURLs
            .filter { ["rssproject", "json"].contains($0.pathExtension.lowercased()) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .prefix(8)
            .map { $0 }
    }

    var body: some View {
        ZStack {
            StudioTheme.background
            .ignoresSafeArea()

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "film.stack.fill")
                            .font(.system(size: 42, weight: .semibold))
                            .foregroundStyle(.tint)
                        Text("RSS Studio")
                            .font(.system(size: 26, weight: .semibold))
                        Text("2D Animation Production")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }

                    Text("Build shots with controlled layers, motion, sound, and reproducible AI rendering.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 12) {
                        Button {
                            projectName = "Untitled Anime"
                            resolution = Canvas(width: 1920, height: 1080)
                            frameRate = 24
                            shotDuration = 4
                            showsNewProject = true
                        } label: {
                            Label("New Project", systemImage: "plus.square.fill")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)

                        Button(action: chooseProject) {
                            Label("Open Project…", systemImage: "folder")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }

                    Spacer()

                    Label("Local-first · Apple Silicon", systemImage: "lock.shield")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(46)
                .frame(width: 380)
                .background(StudioTheme.panel)

                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Recent Projects").font(.title2.bold())
                            Text("Continue where you left off.").foregroundStyle(.secondary)
                        }
                        Spacer()
                    }

                    if recentProjects.isEmpty {
                        ContentUnavailableView(
                            "No Recent Projects",
                            systemImage: "clock.arrow.circlepath",
                            description: Text("Create a project or open an existing .rssproject file.")
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(recentProjects, id: \.self) { url in
                                    RecentProjectButton(url: url, action: { open(url) }, remove: { removeRecent(url) })
                                }
                            }
                        }
                        .id(recentRevision)
                    }
                }
                .padding(40)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(minWidth: 900, minHeight: 620)
        }
        .background(WindowCapture { window = $0 })
        .sheet(isPresented: $showsNewProject) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Create New Project").font(.title2.bold())
                    Text("You can change production settings later.").foregroundStyle(.secondary)
                }
                TextField("Project Name", text: $projectName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(create)
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                    GridRow {
                        Text("Canvas").foregroundStyle(.secondary)
                        Picker("Canvas", selection: $resolution) {
                            Text("HD · 1920 × 1080").tag(Canvas(width: 1920, height: 1080))
                            Text("HD Ready · 1280 × 720").tag(Canvas(width: 1280, height: 720))
                            Text("Square · 1080 × 1080").tag(Canvas(width: 1080, height: 1080))
                        }
                        .labelsHidden()
                    }
                    GridRow {
                        Text("Frame Rate").foregroundStyle(.secondary)
                        Picker("Frame Rate", selection: $frameRate) {
                            Text("24 fps · Animation").tag(24)
                            Text("30 fps").tag(30)
                            Text("60 fps").tag(60)
                        }
                        .labelsHidden()
                    }
                    GridRow {
                        Text("First Shot").foregroundStyle(.secondary)
                        Picker("First Shot", selection: $shotDuration) {
                            ForEach([2.0, 3.0, 4.0, 5.0, 8.0, 10.0], id: \.self) { seconds in
                                Text("\(seconds, format: .number.precision(.fractionLength(0))) seconds").tag(seconds)
                            }
                        }
                        .labelsHidden()
                    }
                }
                .font(.callout)
                HStack {
                    Spacer()
                    Button("Cancel") { showsNewProject = false }
                    Button("Create Project", action: create)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(28)
            .frame(width: 600)
        }
        .alert("Couldn’t Open Project", isPresented: Binding(get: { openError != nil }, set: { if !$0 { openError = nil } })) {
            Button("OK") { openError = nil }
        } message: {
            Text(openError ?? "Unknown error")
        }
    }

    private func create() {
        let name = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        showsNewProject = false
        var project = RSSProject.starter
        project.name = name
        project.canvas = resolution
        project.frameRate = FrameRate(frameRate)
        project.shots[0].resize(to: Int(shotDuration * Double(frameRate)))
        let document = RSSProjectDocument(project: project)
        newDocument(document)
        window?.performClose(nil)
    }

    private func removeRecent(_ url: URL) {
        let controller = NSDocumentController.shared
        let remaining = controller.recentDocumentURLs.filter { $0 != url }
        controller.clearRecentDocuments(nil)
        for item in remaining.reversed() { controller.noteNewRecentDocumentURL(item) }
        recentRevision += 1
    }

    private func chooseProject() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.rssProject, .json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    private func open(_ url: URL) {
        Task {
            do {
                try await openDocument(at: url)
                window?.performClose(nil)
            } catch {
                openError = error.localizedDescription
            }
        }
    }
}

private struct RecentProjectButton: View {
    let url: URL
    let action: () -> Void
    let remove: () -> Void

    private var modified: String? {
        guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return nil }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "film.stack")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 42, height: 42)
                    .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(url.deletingPathExtension().lastPathComponent)
                        .font(.headline)
                        .lineLimit(1)
                    Text(url.deletingLastPathComponent().path(percentEncoded: false))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if let modified {
                    Text(modified)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(StudioTheme.panel)
        .overlay(alignment: .bottom) { Divider() }
        .contextMenu {
            Button("Open", action: action)
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("Remove from Recents", action: remove)
        }
    }
}

struct WindowCapture: NSViewRepresentable {
    let onResolve: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { onResolve(view.window) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { onResolve(view.window) }
    }
}

struct WorkspaceWindowFitter: NSViewRepresentable {
    final class Coordinator { var fitted = false }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard !context.coordinator.fitted, let window = view.window, let screen = window.screen ?? NSScreen.main else { return }
        context.coordinator.fitted = true
        let frame = screen.visibleFrame
        window.setFrame(frame, display: true, animate: true)
    }
}
