import AppKit
import RSSCore
import SwiftUI
import UniformTypeIdentifiers

struct ProjectLaunchView: View {
    @Environment(\.openDocument) private var openDocument
    @Environment(\.newDocument) private var newDocument
    @State private var window: NSWindow?
    @State private var showsNewProject = false
    @State private var projectName = "제목 없는 애니메이션"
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

    private var launchArtwork: NSImage {
        guard let url = Bundle.module.url(forResource: "LaunchArtwork", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return NSImage() }
        return image
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                Image(nsImage: launchArtwork)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 444, height: 700)
                    .offset(x: 22)
                    .clipped()
                    .accessibilityHidden(true)

                VStack(spacing: 12) {
                    LaunchActionButton("새 프로젝트", systemImage: "plus", primary: true, action: beginNewProject)
                    LaunchActionButton("프로젝트 열기…", systemImage: "folder", action: chooseProject)
                }
                .frame(width: 300)
                .padding(.leading, 38)
                .padding(.bottom, 70)
            }
            .frame(width: 400, height: 700)
            .clipped()

            VStack(alignment: .leading, spacing: 22) {
                Text("최근 프로젝트")
                    .font(.title2.bold())

                if recentProjects.isEmpty {
                    ContentUnavailableView("최근 프로젝트 없음", systemImage: "clock.arrow.circlepath")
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
            .padding(.top, 44)
            .padding(.horizontal, 48)
            .padding(.bottom, 36)
            .frame(width: 680, height: 700, alignment: .topLeading)
            .background(StudioTheme.background)
        }
        .frame(width: 1080, height: 700)
        .background(WindowCapture { resolvedWindow in
            window = resolvedWindow
            resolvedWindow?.styleMask.remove(.resizable)
            resolvedWindow?.collectionBehavior.remove(.fullScreenPrimary)
            resolvedWindow?.standardWindowButton(.zoomButton)?.isEnabled = false
        })
        .sheet(isPresented: $showsNewProject) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("새 프로젝트").font(.title2.bold())
                    Text("제작 설정은 나중에도 변경할 수 있습니다.").foregroundStyle(.secondary)
                }
                TextField("프로젝트 이름", text: $projectName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(create)
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                    GridRow {
                        Text("화면 크기").foregroundStyle(.secondary)
                        Picker("화면 크기", selection: $resolution) {
                            Text("HD · 1920 × 1080").tag(Canvas(width: 1920, height: 1080))
                            Text("HD Ready · 1280 × 720").tag(Canvas(width: 1280, height: 720))
                            Text("Square · 1080 × 1080").tag(Canvas(width: 1080, height: 1080))
                        }
                        .labelsHidden()
                    }
                    GridRow {
                        Text("프레임 속도").foregroundStyle(.secondary)
                        Picker("프레임 속도", selection: $frameRate) {
                            Text("24 fps · 애니메이션").tag(24)
                            Text("30 fps").tag(30)
                            Text("60 fps").tag(60)
                        }
                        .labelsHidden()
                    }
                    GridRow {
                        Text("첫 샷 길이").foregroundStyle(.secondary)
                        Picker("첫 샷 길이", selection: $shotDuration) {
                            ForEach([2.0, 3.0, 4.0, 5.0, 8.0, 10.0], id: \.self) { seconds in
                                Text("\(seconds, format: .number.precision(.fractionLength(0)))초").tag(seconds)
                            }
                        }
                        .labelsHidden()
                    }
                }
                .font(.callout)
                HStack {
                    Spacer()
                    Button("취소") { showsNewProject = false }
                    Button("프로젝트 만들기", action: create)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(28)
            .frame(width: 600)
        }
        .alert("프로젝트를 열 수 없습니다", isPresented: Binding(get: { openError != nil }, set: { if !$0 { openError = nil } })) {
            Button("확인") { openError = nil }
        } message: {
            Text(openError ?? "알 수 없는 오류")
        }
    }

    private func beginNewProject() {
        projectName = "제목 없는 애니메이션"
        resolution = Canvas(width: 1920, height: 1080)
        frameRate = 24
        shotDuration = 4
        showsNewProject = true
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
    @State private var isHovering = false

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
        .background(isHovering ? Color.white.opacity(0.09) : StudioTheme.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(isHovering ? 0.16 : 0.07))
        }
        .offset(y: isHovering ? -1 : 0)
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("열기", action: action)
            Button("Finder에서 보기") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("최근 항목에서 제거", action: remove)
        }
    }
}

private struct LaunchActionButton: View {
    let title: String
    let systemImage: String
    let primary: Bool
    let action: () -> Void
    @State private var isHovering = false

    init(_ title: String, systemImage: String, primary: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.primary = primary
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .frame(height: 50)
                .background(
                    primary
                        ? StudioTheme.accent.opacity(isHovering ? 1 : 0.9)
                        : Color.black.opacity(isHovering ? 0.58 : 0.42),
                    in: RoundedRectangle(cornerRadius: 14)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.white.opacity(isHovering ? 0.24 : 0.12))
                }
                .shadow(color: primary ? StudioTheme.accent.opacity(isHovering ? 0.35 : 0.14) : .clear, radius: 14, y: 5)
                .scaleEffect(isHovering ? 1.018 : 1)
                .offset(y: isHovering ? -1 : 0)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .onHover { isHovering = $0 }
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
