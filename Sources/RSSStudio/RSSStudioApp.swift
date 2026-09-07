import RSSCore
import AVKit
import SwiftUI
import UniformTypeIdentifiers

private enum SidebarSelection: Hashable {
    case shot(UUID)
    case character(UUID)
    case location(UUID)
    case style
}

private enum CanvasTool: String, CaseIterable { case foreground, background, brushAdd, brushErase }
private enum ViewerMode: String, CaseIterable { case edit = "Edit", result = "Result", compare = "A/B" }
private enum InspectorTab: String, CaseIterable { case layers = "Layers", motion = "Motion", audio = "Audio", takes = "Takes" }
private enum ProductionWorkspace: String, CaseIterable {
    case project = "PROJECT", board = "BOARD", shot = "SHOT", edit = "EDIT", deliver = "DELIVER"

    var icon: String {
        switch self {
        case .project: "folder"
        case .board: "rectangle.grid.2x2"
        case .shot: "viewfinder"
        case .edit: "timeline.selection"
        case .deliver: "square.and.arrow.up"
        }
    }
}

private struct StudioTaskProgress: Equatable {
    let title: String
    let detail: String
    let startedAt: Date
    let expectedSeconds: TimeInterval
    var fraction: Double? = nil
}

@main
struct RSSStudioApp: App {
    var body: some Scene {
        WindowGroup("RSS Studio", id: "project-launch") {
            ProjectLaunchView()
        }
        .defaultSize(width: 1080, height: 700)

        DocumentGroup(newDocument: RSSProjectDocument()) { file in
            EditorView(project: file.$document.project, assets: file.$document.assets)
        }
        .defaultSize(width: 1480, height: 920)
        Settings { BackendSettingsView() }
    }
}

private struct BackendSettingsView: View {
    private let runtime = SAM21Runtime.resolve(developmentRoot: developmentRoot)
    private let depthRuntime = DepthAnythingRuntime.resolve(developmentRoot: developmentRoot)
    private let qwenRuntime = QwenImageEditRuntime.resolve(developmentRoot: developmentRoot)
    private let ltxRuntime = LTXVideoRuntime.resolve(developmentRoot: developmentRoot)

    var body: some View {
        Form {
            LabeledContent("SAM 2.1 MLX") {
                Label(runtime.isReady ? "Ready" : "Setup required", systemImage: runtime.isReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(runtime.isReady ? .green : .orange)
            }
            if !runtime.isReady {
                Text("Missing: \(runtime.missingComponents.joined(separator: ", "))")
                    .foregroundStyle(.secondary)
            }
            LabeledContent("Weights", value: runtime.weightsURL.path)
                .textSelection(.enabled)
            Divider()
            LabeledContent("Depth Anything V2 Core ML") {
                Label(depthRuntime.isReady ? "Model ready" : "Model required", systemImage: depthRuntime.isReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(depthRuntime.isReady ? .green : .orange)
            }
            LabeledContent("Model", value: depthRuntime.modelURL.path)
                .textSelection(.enabled)
            Divider()
            LabeledContent("Qwen Image Edit 2511 MLX") {
                Label(qwenRuntime.isReady ? "Ready" : qwenRuntime.isRuntimeReady ? "Downloading model" : "Setup required", systemImage: qwenRuntime.isReady ? "checkmark.circle.fill" : "arrow.down.circle")
                    .foregroundStyle(qwenRuntime.isReady ? .green : .orange)
            }
            LabeledContent("Variant", value: "4-bit · local · low-memory")
            Divider()
            LabeledContent("LTX 2.5 MLX") {
                Label(ltxRuntime.isReady ? "Ready" : "Downloading model", systemImage: ltxRuntime.isReady ? "checkmark.circle.fill" : "arrow.down.circle")
                    .foregroundStyle(ltxRuntime.isReady ? .green : .orange)
            }
        }
        .formStyle(.grouped)
        .frame(width: 620, height: 360)
        .padding()
    }
}

private let developmentRoot = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private struct EditorView: View {
    @Binding var project: RSSProject
    @Binding var assets: [String: Data]
    @State private var selection: SidebarSelection?
    @State private var selectedLayerID: UUID?
    @State private var playhead = 0
    @State private var canvasTool = CanvasTool.foreground
    @State private var showsDepth = false
    @State private var renderStatus = "Ready"
    @State private var isRendering = false
    @State private var renderTask: Task<Void, Never>?
    @State private var renderStartedAt: Date?
    @State private var isPlaying = false
    @State private var viewerMode = ViewerMode.edit
    @State private var selectedTakeID: UUID?
    @State private var comparisonTakeID: UUID?
    @State private var projectCheckReport: String?
    @State private var showsProjectSettings = false
    @State private var activeTask: StudioTaskProgress?
    @State private var workspace = ProductionWorkspace.shot

    private var selectedShotIndex: Int? {
        guard case .shot(let id) = selection else { return nil }
        return project.shots.firstIndex { $0.id == id }
    }

    var body: some View {
        VStack(spacing: 0) {
            StudioWorkspaceBar(
                projectName: project.name,
                workspace: $workspace,
                isRendering: isRendering,
                renderStatus: renderStatus,
                addShot: addShot,
                showSettings: { showsProjectSettings = true },
                renderPreview: { render(.preview) },
                renderFinal: { render(.final) }
            )
            Divider()
            workspaceContent
        }
        .frame(minWidth: 1060, minHeight: 680)
        .background(Color(nsColor: .windowBackgroundColor))
        .background(WorkspaceWindowFitter())
        .overlay(alignment: .bottomLeading) {
            if let activeTask {
                StudioTaskProgressView(task: activeTask)
                    .frame(width: 340)
                    .padding(12)
            }
        }
        .onAppear { selection = selection ?? project.shots.first.map { .shot($0.id) } }
        .onChange(of: selection) {
            isPlaying = false
            playhead = 0
            selectedTakeID = nil
            comparisonTakeID = nil
            viewerMode = .edit
        }
        .onChange(of: workspace) {
            switch workspace {
            case .project:
                selection = project.characters.first.map { .character($0.id) }
                    ?? project.locations.first.map { .location($0.id) }
                    ?? .style
            case .board, .shot, .edit:
                if selectedShotIndex == nil { selection = project.shots.first.map { .shot($0.id) } }
            case .deliver:
                break
            }
        }
        .alert("Project Check", isPresented: Binding(get: { projectCheckReport != nil }, set: { if !$0 { projectCheckReport = nil } })) {
            Button("OK") { projectCheckReport = nil }
        } message: {
            Text(projectCheckReport ?? "")
        }
        .sheet(isPresented: $showsProjectSettings) {
            ProjectSettingsView(project: $project)
        }
    }

    @ViewBuilder private var workspaceContent: some View {
        switch workspace {
        case .project:
            projectWorkspace
        case .board:
            BoardWorkspace(project: $project, assets: $assets, selection: $selection) {
                workspace = .shot
            }
        case .shot:
            shotWorkspace
        case .edit:
            EditWorkspace(project: $project, selection: $selection, selectedTakeID: $selectedTakeID) {
                workspace = .shot
                viewerMode = .result
            }
        case .deliver:
            DeliverWorkspace(project: project, isBusy: isRendering, check: checkProject, exportMovie: exportSequence, exportSubtitles: exportSubtitles)
        }
    }

    private var shotWorkspace: some View {
        NavigationSplitView {
            shotSidebar
        } content: {
            VStack(spacing: 0) {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let index = selectedShotIndex {
                    Divider()
                    TimelineView(
                        shot: $project.shots[index],
                        selectedLayerID: selectedLayerID,
                        playhead: $playhead,
                        issueFrames: project.shots[index].takes.first(where: { $0.id == selectedTakeID })?.qualityReport?.issueFrames ?? []
                    )
                    .frame(minHeight: 150, idealHeight: 190, maxHeight: 240)
                    .background(Color(nsColor: .controlBackgroundColor))
                }
            }
            .navigationSplitViewColumnWidth(min: 620, ideal: 820)
            .toolbar {
                Picker("Viewer", selection: $viewerMode) {
                    ForEach(ViewerMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
                Button(isPlaying ? "Stop Timeline" : "Play Timeline", systemImage: isPlaying ? "stop.fill" : "play.fill") { togglePlayback() }
                    .disabled(selectedShotIndex == nil || viewerMode != .edit)
                    .help(isPlaying ? "Stop timeline playback" : "Play the shot timeline")
                Button("Render Preview", systemImage: "play.rectangle") { render(.preview) }
                    .disabled(selectedShotIndex == nil || isRendering || selectedShotIndex.map { project.shots[$0].motionPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } != false)
                    .help("Create a fast preview Take")
                Button("Final", systemImage: "film") { render(.final) }
                    .disabled(selectedShotIndex == nil || isRendering || selectedShotIndex.map { project.shots[$0].motionPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } != false)
                    .help("Create a high-quality final Take")
                if isRendering {
                    Button("Cancel Render", systemImage: "xmark.circle", role: .destructive) { cancelRender() }
                }
                Menu("Export", systemImage: "square.and.arrow.up") {
                    Button("Check Project", systemImage: "checklist") { checkProject() }
                    Divider()
                    Button("Sequence Movie", systemImage: "rectangle.stack.badge.play") { exportSequence() }
                    Button("Subtitles (SRT)", systemImage: "captions.bubble") { exportSubtitles() }
                }
                .disabled(isRendering)
            }
        } detail: {
            Group {
                if let index = selectedShotIndex {
                    LayerInspector(shot: $project.shots[index], assets: $assets, selectedLayerID: $selectedLayerID, playhead: $playhead, selectedTakeID: $selectedTakeID, comparisonTakeID: $comparisonTakeID, viewerMode: $viewerMode, taskProgress: $activeTask, style: $project.style, frameRate: project.frameRate, canvas: project.canvas, characters: project.characters, isRendering: isRendering, renderPreview: { render(.preview) }, renderFinal: { render(.final) })
                } else {
                    ContentUnavailableView("Select a shot", systemImage: "film")
                }
            }
            .navigationSplitViewColumnWidth(min: 390, ideal: 470, max: 620)
        }
    }

    private var projectWorkspace: some View {
        NavigationSplitView {
            projectSidebar
        } detail: {
            content
        }
    }

    private var shotSidebar: some View {
        List(selection: $selection) {
            Section("SHOTS") {
                ForEach(project.shots) { shot in shotRow(shot) }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
    }

    private var projectSidebar: some View {
        List(selection: $selection) {
            Section("CHARACTERS") {
                ForEach(project.characters) { character in characterRow(character) }
                Button("Add Character", systemImage: "plus", action: addCharacter)
            }
            Section("LOCATIONS") {
                ForEach(project.locations) { location in locationRow(location) }
                Button("Add Location", systemImage: "plus", action: addLocation)
            }
            Section("LOOK") {
                Label("Style Bible", systemImage: "paintpalette").tag(SidebarSelection.style)
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 210, ideal: 250, max: 320)
    }

    private func shotRow(_ shot: Shot) -> some View {
        Label(shot.name, systemImage: "film.stack")
            .tag(SidebarSelection.shot(shot.id))
            .contextMenu {
                Button("Duplicate Shot", systemImage: "plus.square.on.square") { duplicateShot(shot.id) }
                Button("Delete Shot", systemImage: "trash", role: .destructive) { deleteShot(shot.id) }
                    .disabled(project.shots.count == 1)
            }
    }

    private func characterRow(_ character: CharacterBible) -> some View {
        Label(character.name, systemImage: "person.crop.rectangle.stack")
            .tag(SidebarSelection.character(character.id))
    }

    private func locationRow(_ location: LocationBible) -> some View {
        Label(location.name, systemImage: "building.2.crop.circle")
            .tag(SidebarSelection.location(location.id))
    }

    private func addShot() {
        let number = (project.shots.count + 1) * 10
        let shot = Shot(name: "SH\(String(format: "%03d", number))")
        project.shots.append(shot)
        selection = .shot(shot.id)
    }

    private func addCharacter() {
        let character = CharacterBible(name: "New Character")
        project.characters.append(character)
        selection = .character(character.id)
    }

    private func addLocation() {
        let location = LocationBible(name: "New Location")
        project.locations.append(location)
        selection = .location(location.id)
    }

    @ViewBuilder private var content: some View {
        switch selection {
        case .shot:
            if let index = selectedShotIndex {
                Group {
                    if viewerMode == .result, let url = selectedTakeURL(for: project.shots[index]) {
                        ResultPlayerView(url: url, frameRate: project.frameRate, frameCount: project.shots[index].frameCount, playhead: $playhead)
                            .id(url)
                    } else if viewerMode == .result {
                        ContentUnavailableView("No playable Take", systemImage: "film", description: Text("Render a preview, then choose Preview on a completed Take."))
                    } else if viewerMode == .compare,
                              let primary = selectedTakeURL(for: project.shots[index]),
                              let secondary = takeURL(comparisonTakeID, in: project.shots[index]) {
                        HStack(spacing: 1) {
                            ResultPlayerView(url: primary, frameRate: project.frameRate, frameCount: project.shots[index].frameCount, playhead: $playhead)
                            ResultPlayerView(url: secondary, frameRate: project.frameRate, frameCount: project.shots[index].frameCount, playhead: $playhead, synchronizesPlayhead: false)
                        }
                    } else if viewerMode == .compare {
                        ContentUnavailableView("Choose Two Takes", systemImage: "rectangle.split.2x1", description: Text("Preview one Take, then choose Compare on another."))
                    } else {
                        CanvasPreview(shot: $project.shots[index], frame: playhead, assets: $assets, canvas: project.canvas, selectedLayerID: selectedLayerID, tool: canvasTool, showsDepth: showsDepth)
                    }
                }
                    .navigationTitle(project.shots[index].name)
                    .toolbar {
                        Picker("Mask Tool", selection: $canvasTool) {
                            Text("FG Point").tag(CanvasTool.foreground)
                            Text("BG Point").tag(CanvasTool.background)
                            Text("Add Brush").tag(CanvasTool.brushAdd)
                            Text("Erase Brush").tag(CanvasTool.brushErase)
                        }
                        .pickerStyle(.segmented)
                        Toggle("Depth", systemImage: "mountain.2", isOn: $showsDepth)
                            .disabled(selectedLayerDepth == nil)
                    }
            }
        case .character(let id):
            if let index = project.characters.firstIndex(where: { $0.id == id }) {
                CharacterBibleEditor(character: $project.characters[index], assets: $assets)
            }
        case .location(let id):
            if let index = project.locations.firstIndex(where: { $0.id == id }) {
                LocationBibleEditor(location: $project.locations[index])
            }
        case .style:
            StyleBibleEditor(style: $project.style, assets: $assets)
        case nil:
            ContentUnavailableView("Select a project item", systemImage: "sidebar.left")
        }
    }

    private var selectedLayerDepth: AssetReference? {
        guard let index = selectedShotIndex, let selectedLayerID else { return nil }
        return project.shots[index].layers.first { $0.id == selectedLayerID }?.depth
    }

    private func selectedTakeURL(for shot: Shot) -> URL? {
        let take = shot.takes.first { $0.id == selectedTakeID }
            ?? shot.takes.first { $0.isPromoted && $0.status == .completed }
            ?? shot.takes.reversed().first { $0.status == .completed && $0.outputRelativePath.map(isPlayableMovie) == true }
        guard let path = take?.outputRelativePath, isPlayableMovie(path), FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(filePath: path)
    }

    private func takeURL(_ id: UUID?, in shot: Shot) -> URL? {
        guard let id, let path = shot.takes.first(where: { $0.id == id && $0.status == .completed })?.outputRelativePath,
              isPlayableMovie(path), FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(filePath: path)
    }

    private func duplicateShot(_ id: UUID) {
        guard let index = project.shots.firstIndex(where: { $0.id == id }) else { return }
        let copy = project.shots[index].duplicated()
        project.shots.insert(copy, at: index + 1)
        selection = .shot(copy.id)
        selectedLayerID = nil
        playhead = 0
    }

    private func deleteShot(_ id: UUID) {
        guard project.shots.count > 1, let index = project.shots.firstIndex(where: { $0.id == id }) else { return }
        project.shots.remove(at: index)
        selection = .shot(project.shots[min(index, project.shots.count - 1)].id)
        selectedLayerID = nil
        playhead = 0
    }

    private func render(_ quality: RenderQuality) {
        guard let shotIndex = selectedShotIndex else { return }
        let takeNumber = (project.shots[shotIndex].takes.map(\.number).max() ?? 0) + 1
        let take = Take(number: takeNumber, rendererID: project.shots[shotIndex].preferredRendererID ?? "automatic", status: .rendering)
        project.shots[shotIndex].takes.append(take)
        let requestProject = project
        let shotID = project.shots[shotIndex].id
        isRendering = true
        renderStartedAt = .now
        renderStatus = "Rendering \(project.shots[shotIndex].name) take \(takeNumber)…"
        activeTask = StudioTaskProgress(title: "Rendering \(project.shots[shotIndex].name)", detail: quality == .preview ? "Creating preview Take" : "Creating final Take", startedAt: .now, expectedSeconds: quality == .preview ? 600 : 1_200)

        renderTask = Task {
            do {
                let router = RenderRouter()
                await router.register(MetalCompositorRenderer())
                await router.register(ManifestRenderer())
                let ltx = LTXVideoRuntime.resolve(developmentRoot: developmentRoot)
                if ltx.isReady { await router.register(LTXVideoRenderer(runtime: ltx)) }
                let pluginRoot = try renderDirectory(projectID: requestProject.id, shotID: shotID)
                    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                    .appending(path: "Renderers", directoryHint: .isDirectory)
                for plugin in try RendererPluginManifest.load(from: pluginRoot) {
                    await router.register(ExternalProcessRenderer(manifest: plugin.manifest, pluginDirectory: plugin.directory))
                }
                let output = try renderDirectory(projectID: requestProject.id, shotID: shotID)
                let request = RenderRequest(project: requestProject, shotID: shotID, quality: quality, outputDirectory: output, assets: assets) { progress in
                    Task { @MainActor in
                        activeTask = StudioTaskProgress(title: "Rendering \(requestProject.shots[shotIndex].name)", detail: progress.stage, startedAt: renderStartedAt ?? .now, expectedSeconds: quality == .preview ? 600 : 1_200, fraction: progress.fraction)
                    }
                }
                let plan = try RenderPlanCompiler().compile(request)
                if let currentShot = project.shots.firstIndex(where: { $0.id == shotID }),
                   let takeIndex = project.shots[currentShot].takes.firstIndex(where: { $0.id == take.id }) {
                    project.shots[currentShot].takes[takeIndex].renderPlan = plan
                }
                let result = try await ShotEngine(router: router).render(request)
                activeTask = StudioTaskProgress(title: "Checking Take quality", detail: "Measuring motion and frame stability", startedAt: .now, expectedSeconds: 15, fraction: 0.98)
                let report = isPlayableMovie(result.outputURL.path) ? try? await VideoQualityAnalyzer().analyze(result.outputURL) : nil
                let identitySource = requestProject.shots[shotIndex].layers.first(where: { $0.isVisible && $0.source != nil })?.source.flatMap { request.data(for: $0) }
                var identity: VisualIdentityReport?
                if let identitySource, isPlayableMovie(result.outputURL.path) {
                    identity = try? await VisualIdentityAnalyzer().analyze(referenceData: identitySource, videoURL: result.outputURL)
                }
                if let currentShot = project.shots.firstIndex(where: { $0.id == shotID }),
                   let takeIndex = project.shots[currentShot].takes.firstIndex(where: { $0.id == take.id }) {
                    project.shots[currentShot].takes[takeIndex].rendererID = result.rendererID
                    project.shots[currentShot].takes[takeIndex].status = .completed
                    project.shots[currentShot].takes[takeIndex].outputRelativePath = result.outputURL.path
                    project.shots[currentShot].takes[takeIndex].qualityReport = report
                    project.shots[currentShot].takes[takeIndex].identityReport = identity
                    selectedTakeID = take.id
                    if isPlayableMovie(result.outputURL.path) { viewerMode = .result }
                    renderStatus = "Take \(takeNumber) complete"
                }
            } catch is CancellationError {
                if let currentShot = project.shots.firstIndex(where: { $0.id == shotID }),
                   let takeIndex = project.shots[currentShot].takes.firstIndex(where: { $0.id == take.id }) {
                    project.shots[currentShot].takes[takeIndex].status = .failed
                    project.shots[currentShot].takes[takeIndex].notes = "Cancelled"
                }
                renderStatus = "Render cancelled"
            } catch {
                if let currentShot = project.shots.firstIndex(where: { $0.id == shotID }),
                   let takeIndex = project.shots[currentShot].takes.firstIndex(where: { $0.id == take.id }) {
                    project.shots[currentShot].takes[takeIndex].status = .failed
                    project.shots[currentShot].takes[takeIndex].notes = error.localizedDescription
                }
                renderStatus = error.localizedDescription
            }
            isRendering = false
            renderStartedAt = nil
            renderTask = nil
            activeTask = nil
        }
    }

    private func cancelRender() {
        renderStatus = "Cancelling render…"
        renderTask?.cancel()
    }

    private func togglePlayback() {
        guard let shotIndex = selectedShotIndex else { return }
        if isPlaying {
            isPlaying = false
            return
        }
        if playhead >= project.shots[shotIndex].frameCount - 1 { playhead = 0 }
        isPlaying = true
        Task { @MainActor in
            let frameDuration = UInt64(1_000_000_000 / max(project.frameRate.value, 1))
            while isPlaying, let currentShot = selectedShotIndex {
                try? await Task.sleep(nanoseconds: frameDuration)
                guard isPlaying else { break }
                if playhead >= project.shots[currentShot].frameCount - 1 {
                    isPlaying = false
                } else {
                    playhead += 1
                }
            }
        }
    }

    private func exportSequence() {
        isRendering = true
        renderStatus = "Exporting promoted takes…"
        activeTask = StudioTaskProgress(title: "Exporting movie", detail: "Joining promoted Takes into the final sequence", startedAt: .now, expectedSeconds: 90)
        let snapshot = project
        Task {
            do {
                let support = try FileManager.default.url(for: .moviesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let output = support.appending(path: "\(snapshot.name)-\(UUID().uuidString.prefix(8)).mov")
                try await SequenceExporter().export(snapshot, to: output)
                renderStatus = "Sequence export complete"
                NSWorkspace.shared.activateFileViewerSelecting([output])
            } catch {
                renderStatus = error.localizedDescription
            }
            isRendering = false
            activeTask = nil
        }
    }

    private func exportSubtitles() {
        do {
            let movies = try FileManager.default.url(for: .moviesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let output = movies.appending(path: "\(project.name)-\(UUID().uuidString.prefix(8)).srt")
            try SubtitleExporter().export(project, to: output)
            renderStatus = "Subtitle export complete"
            NSWorkspace.shared.activateFileViewerSelecting([output])
        } catch {
            renderStatus = error.localizedDescription
        }
    }

    private func checkProject() {
        let issues = ProductionChecker().check(project)
        projectCheckReport = issues.isEmpty ? "Ready for final export." : issues.map {
            let symbol = switch $0.severity { case .blocking: "⛔️"; case .warning: "⚠️"; case .info: "ℹ️" }
            return "\(symbol) \($0.message)"
        }.joined(separator: "\n")
    }

    private func renderDirectory(projectID: UUID, shotID: UUID) throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return support.appending(path: "RSS Studio/Renders/\(projectID)/\(shotID)", directoryHint: .isDirectory)
    }
}

private struct StudioWorkspaceBar: View {
    let projectName: String
    @Binding var workspace: ProductionWorkspace
    let isRendering: Bool
    let renderStatus: String
    let addShot: () -> Void
    let showSettings: () -> Void
    let renderPreview: () -> Void
    let renderFinal: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "r.square.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 0) {
                    Text("RSS Studio").font(.headline)
                    Text(projectName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(width: 190, alignment: .leading)

            HStack(spacing: 2) {
                ForEach(ProductionWorkspace.allCases, id: \.self) { item in
                    Button {
                        workspace = item
                    } label: {
                        VStack(spacing: 4) {
                            Label(item.rawValue, systemImage: item.icon)
                                .labelStyle(.titleAndIcon)
                                .font(.caption.weight(.semibold))
                            Capsule()
                                .fill(workspace == item ? Color.accentColor : .clear)
                                .frame(height: 2)
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 7)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(workspace == item ? .primary : .secondary)
                    .help("Open the \(item.rawValue.capitalized) workspace")
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 8) {
                Label(isRendering ? renderStatus : "Saved automatically", systemImage: isRendering ? "gearshape.2" : "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: 160, alignment: .trailing)
                Menu("Create", systemImage: "plus") {
                    Button("New Shot", systemImage: "film.stack", action: addShot)
                    Button("Project Settings", systemImage: "gearshape", action: showSettings)
                }
                .help("Create a shot or change project settings")
                Menu("Render", systemImage: "play.rectangle") {
                    Button("Create Preview", systemImage: "play.rectangle", action: renderPreview)
                    Button("Create Final", systemImage: "film", action: renderFinal)
                }
                .disabled(isRendering)
                .help("Render the selected shot")
            }
            .frame(width: 330, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 58)
        .background(.bar)
    }
}

private struct BoardWorkspace: View {
    @Binding var project: RSSProject
    @Binding var assets: [String: Data]
    @Binding var selection: SidebarSelection?
    let openShot: () -> Void

    private var selectedIndex: Int? {
        guard case .shot(let id) = selection else { return project.shots.indices.first }
        return project.shots.firstIndex { $0.id == id }
    }

    var body: some View {
        HSplitView {
            List(selection: $selection) {
                Section("SHOTS") {
                    ForEach(project.shots) { shot in
                        Label(shot.name, systemImage: "film.stack")
                            .tag(SidebarSelection.shot(shot.id))
                    }
                }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 190, idealWidth: 220, maxWidth: 280)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 320), spacing: 14)], spacing: 14) {
                    ForEach(Array(project.shots.enumerated()), id: \.element.id) { index, shot in
                        Button {
                            selection = .shot(shot.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack {
                                    Color.black
                                    if let image = thumbnail(for: shot) {
                                        Image(nsImage: image).resizable().scaledToFit()
                                    } else {
                                        Image(systemName: "photo").font(.largeTitle).foregroundStyle(.tertiary)
                                    }
                                }
                                .aspectRatio(16 / 9, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                HStack {
                                    Text(String(format: "%02d", index + 1)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    Text(shot.name).font(.headline).lineLimit(1)
                                    Spacer()
                                    Text(String(format: "%.1fs", Double(shot.frameCount) / project.frameRate.value)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(9)
                            .background(selection == .shot(shot.id) ? Color.accentColor.opacity(0.16) : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(selection == .shot(shot.id) ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selection == .shot(shot.id) ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture(count: 2).onEnded { openShot() })
                    }
                }
                .padding(18)
            }
            .frame(minWidth: 500)

            if let index = selectedIndex {
                Form {
                    Section("SHOT DETAILS") {
                        TextField("Name", text: $project.shots[index].name)
                        LabeledContent("Duration") { Text("\(project.shots[index].frameCount) frames") }
                        TextField("Direction", text: $project.shots[index].motionPrompt, axis: .vertical).lineLimit(4...8)
                    }
                    Section {
                        Button("Open in Shot Workspace", systemImage: "viewfinder", action: openShot)
                            .buttonStyle(.borderedProminent)
                    }
                }
                .formStyle(.grouped)
                .frame(minWidth: 280, idealWidth: 330, maxWidth: 420)
            }
        }
    }

    private func thumbnail(for shot: Shot) -> NSImage? {
        guard let path = shot.layers.first(where: { $0.isVisible && $0.source != nil })?.source?.relativePath else { return nil }
        return assets[URL(filePath: path).lastPathComponent].flatMap(NSImage.init(data:))
    }
}

private struct EditWorkspace: View {
    @Binding var project: RSSProject
    @Binding var selection: SidebarSelection?
    @Binding var selectedTakeID: UUID?
    let openTake: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sequence").font(.title2.weight(.semibold))
                    Text("Arrange promoted Takes and review the full cut.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(project.shots.count) shots · \(totalDuration, specifier: "%.1f")s")
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(16)
            Divider()
            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 3) {
                        ForEach(Array(project.shots.enumerated()), id: \.element.id) { index, shot in
                            Button {
                                selection = .shot(shot.id)
                                selectedTakeID = shot.takes.first(where: { $0.isPromoted })?.id
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("\(index + 1)  \(shot.name)").font(.caption.weight(.semibold))
                                    Spacer()
                                    Text(shot.takes.contains(where: { $0.isPromoted }) ? "Promoted Take" : "No promoted Take")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                .padding(10)
                                .frame(width: max(150, CGFloat(shot.frameCount) * 0.8), height: 92, alignment: .leading)
                                .background(selection == .shot(shot.id) ? Color.accentColor.opacity(0.2) : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Divider().frame(width: max(900, CGFloat(project.shots.reduce(0) { $0 + $1.frameCount }) * 0.8))
                    HStack(spacing: 3) {
                        ForEach(project.shots) { shot in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(shot.audioClips.isEmpty ? Color.secondary.opacity(0.12) : Color.green.opacity(0.35))
                                .frame(width: max(150, CGFloat(shot.frameCount) * 0.8), height: 48)
                                .overlay(alignment: .leading) { Label(shot.audioClips.isEmpty ? "No audio" : "Audio", systemImage: "waveform").font(.caption).padding(8) }
                        }
                    }
                }
                .padding(20)
            }
            HStack {
                Text("Select a shot to inspect its promoted Take.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Open Selected Take", systemImage: "play.rectangle", action: openTake)
                    .buttonStyle(.borderedProminent)
                    .disabled(selectedTakeID == nil)
            }
            .padding(12)
            .background(.bar)
        }
    }

    private var totalDuration: Double { Double(project.shots.reduce(0) { $0 + $1.frameCount }) / project.frameRate.value }
}

private struct DeliverWorkspace: View {
    let project: RSSProject
    let isBusy: Bool
    let check: () -> Void
    let exportMovie: () -> Void
    let exportSubtitles: () -> Void

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 16) {
                deliverCard("Export Check", icon: "checklist") {
                    readiness("Shots prepared", ready: !project.shots.isEmpty)
                    readiness("Promoted Takes", ready: project.shots.allSatisfy { $0.takes.contains(where: { $0.isPromoted }) })
                    readiness("Audio", ready: project.shots.contains { !$0.audioClips.isEmpty })
                    Button("Check Project", systemImage: "checkmark.seal", action: check)
                }
                deliverCard("Master Movie", icon: "film") {
                    LabeledContent("Resolution", value: "\(project.canvas.width) × \(project.canvas.height)")
                    LabeledContent("Frame Rate", value: "\(Int(project.frameRate.value)) fps")
                    LabeledContent("Format", value: "QuickTime Movie")
                    Button("Export Movie", systemImage: "square.and.arrow.up", action: exportMovie)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(isBusy)
                }
                deliverCard("Subtitles", icon: "captions.bubble") {
                    Text("Export dialogue cues as an SRT subtitle file.").foregroundStyle(.secondary)
                    LabeledContent("Dialogue cues", value: "\(project.shots.reduce(0) { $0 + $1.dialogueCues.count })")
                    Button("Export SRT", systemImage: "captions.bubble", action: exportSubtitles)
                        .controlSize(.large)
                        .disabled(isBusy)
                }
            }
            .padding(20)
        }
    }

    private func readiness(_ title: String, ready: Bool) -> some View {
        Label(title, systemImage: ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
            .foregroundStyle(ready ? .green : .orange)
    }

    private func deliverCard<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon).font(.title3.weight(.semibold))
            Divider()
            content()
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 280, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
    }
}

private struct StudioTaskProgressView: View {
    let task: StudioTaskProgress

    var body: some View {
        SwiftUI.TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = max(0, context.date.timeIntervalSince(task.startedAt))
            let progress = task.fraction ?? min(elapsed / max(task.expectedSeconds, 1), 0.95)
            let remaining = max(0, Int(task.expectedSeconds - elapsed))
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Label(task.title, systemImage: "gearshape.2.fill")
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Text(task.fraction == nil ? "about \(Self.duration(remaining)) left" : "\(Int((progress * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress)
                Text(task.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.separator))
            .shadow(radius: 8, y: 3)
        }
    }

    private static func duration(_ seconds: Int) -> String {
        seconds >= 60 ? "\(Int(ceil(Double(seconds) / 60))) min" : "\(seconds) sec"
    }
}

private struct LayerInspector: View {
    @Binding var shot: Shot
    @Binding var assets: [String: Data]
    @Binding var selectedLayerID: UUID?
    @Binding var playhead: Int
    @Binding var selectedTakeID: UUID?
    @Binding var comparisonTakeID: UUID?
    @Binding var viewerMode: ViewerMode
    @Binding var taskProgress: StudioTaskProgress?
    @Binding var style: StyleBible
    let frameRate: FrameRate
    let canvas: RSSCore.Canvas
    let characters: [CharacterBible]
    let isRendering: Bool
    let renderPreview: () -> Void
    let renderFinal: () -> Void
    @State private var importError: String?
    @State private var isSegmenting = false
    @State private var isProcessingDepth = false
    @State private var rendererChoices = [RendererChoice.metal, .manifest]
    @State private var isRetaking = false
    @State private var editPrompt = ""
    @State private var isAIEditing = false
    @State private var editSteps = 12
    @State private var editSeed = 0
    @State private var editReferencePath: String?
    @State private var inspectorTab = InspectorTab.layers
    @State private var retakeStartFrame = 0
    @State private var retakeEndFrame = 47

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
            if inspectorTab == .layers && !shot.layers.contains(where: { $0.source != nil }) {
                GroupBox("Start this Shot") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. Import an image  2. Choose a renderer  3. Render Preview  4. Review the Take")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Import First Image", systemImage: "photo.badge.plus") { importImage() }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(8)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Shot", systemImage: "film")
                        .font(.headline)
                    Spacer()
                    Text("1920 × 1080 · \(Int(frameRate.value)) fps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    TextField("Shot Name", text: $shot.name)
                        .textFieldStyle(.roundedBorder)
                    Picker("Duration", selection: Binding(
                        get: { Int((Double(shot.frameCount) / frameRate.value).rounded()) },
                        set: { seconds in
                            shot.resize(to: Int(Double(seconds) * frameRate.value))
                            playhead = min(playhead, shot.frameCount - 1)
                        })) {
                            ForEach(2...10, id: \.self) { Text("\($0)s").tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 74)
                }
                Text("\(shot.frameCount) frames")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            if inspectorTab == .motion {
            Picker("Renderer", selection: $shot.preferredRendererID) {
                Text("Automatic").tag(String?.none)
                ForEach(rendererChoices) { choice in
                    Text(choice.name).tag(Optional(choice.id))
                }
            }
            .pickerStyle(.menu)
            .padding(8)
            MotionDirectionEditor(shot: $shot)
            HStack {
                Picker("Generation Quality", selection: $shot.motionQuality) {
                    Text("Fast").tag(VideoGenerationQuality.fast)
                    Text("Balanced").tag(VideoGenerationQuality.balanced)
                    Text("High").tag(VideoGenerationQuality.high)
                }
                .pickerStyle(.segmented)
                TextField("Seed", value: $shot.motionSeed, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                Button("Random Seed", systemImage: "dice") {
                    shot.motionSeed = Int.random(in: 0...Int(Int32.max))
                }
                .labelStyle(.iconOnly)
            }
            .padding(8)
            PerformanceBeatEditor(shot: $shot, playhead: $playhead)
            }
            if inspectorTab == .layers {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], alignment: .leading, spacing: 8) {
                Button("Import Image", systemImage: "photo.badge.plus") { importImage() }
                Button("Import Audio", systemImage: "waveform.badge.plus") { importAudio() }
                Button("Add Empty Layer", systemImage: "square.3.layers.3d") { addLayer() }
            }
            .padding(8)
            List(selection: $selectedLayerID) {
                Section("Layers") {
                    ForEach($shot.layers) { $layer in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Button {
                                    layer.isVisible.toggle()
                                } label: {
                                    Image(systemName: layer.isVisible ? "eye" : "eye.slash")
                                }
                                .buttonStyle(.plain)
                                .help(layer.isVisible ? "Hide layer" : "Show layer")
                                TextField("Layer Name", text: $layer.name)
                                    .textFieldStyle(.plain)
                            }
                            HStack(spacing: 8) {
                                Picker("Type", selection: $layer.kind) {
                                    ForEach(LayerKind.allCases, id: \.self) { kind in
                                        Text(kind.rawValue.capitalized).tag(kind)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                Picker("Protection", selection: $layer.lockPolicy) {
                                    ForEach(LockPolicy.allCases, id: \.self) { policy in
                                        Text(policy.rawValue).tag(policy)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.vertical, 4)
                        .tag(layer.id)
                        .contextMenu {
                            Button("Duplicate Layer", systemImage: "plus.square.on.square") { duplicateLayer(layer.id) }
                            Button("Delete Layer", systemImage: "trash", role: .destructive) { deleteLayer(layer.id) }
                        }
                    }
                    .onMove { shot.layers.move(fromOffsets: $0, toOffset: $1) }
                }
            }
            .frame(minHeight: 170, idealHeight: 220, maxHeight: 280)
            if let selectedLayerID {
                LayerTransformEditor(shot: $shot, layerID: selectedLayerID, frame: playhead)
                    .id("\(selectedLayerID)-\(playhead)")
                HStack {
                    Button("Segment with SAM", systemImage: "wand.and.stars") { segment(layerID: selectedLayerID) }
                        .disabled(isSegmenting || shot.layers.first(where: { $0.id == selectedLayerID })?.maskPoints.isEmpty != false)
                    Button("Clear Points") {
                        if let index = shot.layers.firstIndex(where: { $0.id == selectedLayerID }) { shot.layers[index].maskPoints = [] }
                    }
                    Button("Generate Depth", systemImage: "square.3.layers.3d.down.right") { generateDepth(layerID: selectedLayerID) }
                        .disabled(isProcessingDepth || shot.layers.first(where: { $0.id == selectedLayerID })?.source == nil)
                    if isSegmenting { ProgressView().controlSize(.small) }
                    if isProcessingDepth { ProgressView().controlSize(.small) }
                }
                .padding(.horizontal, 8)
                if shot.layers.first(where: { $0.id == selectedLayerID })?.depth != nil {
                    HStack {
                        Label("Depth map ready", systemImage: "checkmark.circle.fill")
                            .font(.caption).foregroundStyle(.green)
                        Button("Delete Depth", systemImage: "trash", role: .destructive) { deleteDepth(layerID: selectedLayerID) }
                    }
                    .padding(.horizontal, 8)
                }
                if shot.layers.first(where: { $0.id == selectedLayerID })?.approval == .generated {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading) {
                        Button("Approve", systemImage: "checkmark.circle.fill") { approve(layerID: selectedLayerID) }
                        Button("Save Look to Style Bible", systemImage: "paintpalette") { saveLookToStyleBible(layerID: selectedLayerID) }
                        Button("Reject", systemImage: "xmark.circle") { reject(layerID: selectedLayerID) }
                    }
                    .padding(.horizontal, 8)
                }
                if let recipe = shot.layers.first(where: { $0.id == selectedLayerID })?.imageEditRecipe {
                    HStack {
                        Label("Qwen · \(recipe.steps) steps · seed \(recipe.seed)", systemImage: "clock.arrow.circlepath")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Load Recipe") { loadRecipe(recipe) }
                    }
                    .padding(.horizontal, 8)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("AI Image Edit").font(.headline)
                    TextField("Describe the new shot image", text: $editPrompt, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(2...5)
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                        GridRow {
                            Text("Quality").foregroundStyle(.secondary)
                            Picker("Quality", selection: $editSteps) {
                                Text("Draft").tag(4)
                                Text("Balanced").tag(12)
                                Text("Final").tag(20)
                            }.labelsHidden()
                        }
                        GridRow {
                            Text("Identity").foregroundStyle(.secondary)
                            Picker("Identity Reference", selection: $editReferencePath) {
                                Text("No Reference").tag(String?.none)
                                ForEach(approvedCharacterReferences, id: \.path) { reference in
                                    Text(reference.label).tag(Optional(reference.path))
                                }
                            }.labelsHidden()
                        }
                        GridRow {
                            Text("Seed").foregroundStyle(.secondary)
                            TextField("Seed", value: $editSeed, format: .number)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    Button("Edit with Qwen", systemImage: "wand.and.stars") { editWithQwen(layerID: selectedLayerID) }
                        .buttonStyle(.borderedProminent)
                        .disabled(isAIEditing || editPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || shot.layers.first(where: { $0.id == selectedLayerID })?.source == nil)
                    if isAIEditing { ProgressView().controlSize(.small) }
                }
                .padding(.horizontal, 8)
            }
            }
            if inspectorTab == .motion {
            Divider()
            CameraKeyframeEditor(shot: $shot, frame: playhead)
                .id("camera-\(playhead)")
            Divider()
            InteractionEditor(shot: $shot, frame: playhead)
            }
            if inspectorTab == .audio {
            AudioClipEditor(shot: $shot)
            Divider()
            DialogueEditor(shot: $shot, characters: characters, frame: playhead)
            }
            if inspectorTab == .takes {
                GroupBox("Render Workflow") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("1. Create Preview  →  2. Review motion  →  3. Create Final")
                            .font(.caption).foregroundStyle(.secondary)
                        Picker("Quality Check", selection: $shot.qualityStandard) {
                            ForEach(TakeQualityStandard.allCases, id: \.self) { standard in
                                Text(standard.displayName).tag(standard)
                            }
                        }
                        Label("Quality checks are advisory. They never block Review, Final render, selection, or export.", systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Text("Partial Retake").font(.caption.weight(.semibold))
                            Stepper("From F\(retakeStartFrame + 1)", value: $retakeStartFrame, in: 0...max(shot.frameCount - 1, 0))
                                .onChange(of: retakeStartFrame) { retakeEndFrame = max(retakeEndFrame, retakeStartFrame) }
                            Stepper("To F\(min(retakeEndFrame, shot.frameCount - 1) + 1)", value: $retakeEndFrame, in: retakeStartFrame...max(shot.frameCount - 1, retakeStartFrame))
                            Button("Use Playhead") {
                                retakeStartFrame = playhead
                                retakeEndFrame = min(playhead + max(Int(frameRate.value * 2) - 1, 0), shot.frameCount - 1)
                            }
                            .controlSize(.small)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            readinessRow("Source image", ready: hasVisibleSource, detail: hasVisibleSource ? "Ready" : "Import or generate a Shot image")
                            readinessRow("Motion direction", ready: hasMotionDirection, detail: hasMotionDirection ? "Ready" : "Describe the action in Motion")
                            readinessRow("Video renderer", ready: hasVideoRenderer, detail: hasVideoRenderer ? "LTX 2.5 ready" : "LTX 2.5 is unavailable")
                            readinessRow("Identity lock", ready: hasIdentityReference, detail: hasIdentityReference ? "Approved reference linked" : "Recommended before Final")
                            readinessRow("Style lock", ready: approvedStyleReference != nil, detail: approvedStyleReference != nil ? "Approved look linked" : "Default TV-anime look")
                        }
                        .padding(9)
                        .background(Color(nsColor: .textBackgroundColor).opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                        HStack {
                            Button("Create Preview", systemImage: "play.rectangle", action: renderPreview)
                                .buttonStyle(.borderedProminent)
                            Button("Create Final", systemImage: "film", action: renderFinal)
                            Spacer()
                        }
                        .disabled(isRendering || !canGenerateMotion)
                    }
                }
                .padding(8)
                Label("Rendered Takes", systemImage: "film.stack")
                    .font(.headline).padding(.horizontal, 8)
                if shot.takes.isEmpty {
                    ContentUnavailableView("No Takes Yet", systemImage: "film", description: Text("Render a preview to create the first Take."))
                        .frame(maxWidth: .infinity, minHeight: 180)
                } else {
                    LazyVStack(spacing: 8) {
                    ForEach(Array(shot.takes.indices.reversed()), id: \.self) { index in
                        TakeRow(
                            take: $shot.takes[index],
                            isSelected: selectedTakeID == shot.takes[index].id,
                            preview: {
                                selectedTakeID = shot.takes[index].id
                                viewerMode = .result
                            },
                            compare: {
                                comparisonTakeID = shot.takes[index].id
                                viewerMode = .compare
                            },
                            promote: { shot.promoteTake(shot.takes[index].id) },
                            retake: { retake(from: index) },
                            retry: { retake(from: index) },
                            improve: { retake(from: index, applyingFixes: true) },
                            patch: { retakeRange(from: index, range: FrameRange(start: min(retakeStartFrame, shot.frameCount - 1), end: min(max(retakeEndFrame, retakeStartFrame), shot.frameCount - 1))) },
                            analyze: { analyzeTake(at: index) },
                            delete: { deleteTake(at: index) },
                            isRetaking: isRetaking,
                            qualityStandard: shot.qualityStandard,
                            allowsCompositionChange: shot.tracks.contains { $0.target == .camera }
                        )
                    }
                    }
                    .padding(.horizontal, 8)
                }
            }
            }
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                Picker("Inspector", selection: $inspectorTab) {
                    ForEach(InspectorTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                Divider()
            }
            .background(.bar)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .navigationTitle("Shot")
        .toolbar {
            Button("Import Image", systemImage: "photo.badge.plus") { importImage() }
                .help("Import an image into the current Shot")
            Button("Import Audio", systemImage: "waveform.badge.plus") { importAudio() }
                .help("Import dialogue, music, or sound")
            Button("Add Layer", systemImage: "square.3.layers.3d") { addLayer() }
                .help("Add an empty production layer")
        }
        .alert("Couldn’t Import File", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "Unknown error")
        }
        .task { rendererChoices = RendererChoice.installed() }
    }

    private func importImage() {
        guard let url = chooseFile(ofType: .image) else { return }
        do {
            let storedName = "\(UUID().uuidString)-\(url.lastPathComponent)"
            assets[storedName] = try Data(contentsOf: url)
            let reference = AssetReference(name: url.deletingPathExtension().lastPathComponent, relativePath: "Assets/\(storedName)")
            let layer = Layer(name: reference.name, kind: .character, source: reference, lockPolicy: .identity)
            shot.layers.insert(layer, at: 0)
            selectedLayerID = layer.id
        } catch { importError = error.localizedDescription }
    }

    private func importAudio() {
        guard let url = chooseFile(ofType: .audio) else { return }
        do {
            let storedName = "\(UUID().uuidString)-\(url.lastPathComponent)"
            assets[storedName] = try Data(contentsOf: url)
            let reference = AssetReference(name: url.deletingPathExtension().lastPathComponent, relativePath: "Assets/\(storedName)")
            shot.audioClips.append(AudioClip(name: reference.name, source: reference, startFrame: playhead, frameCount: shot.frameCount - playhead))
        } catch { importError = error.localizedDescription }
    }

    private func chooseFile(ofType type: UTType) -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func segment(layerID: UUID) {
        guard let index = shot.layers.firstIndex(where: { $0.id == layerID }),
              let source = shot.layers[index].source,
              let sourceData = assets[URL(filePath: source.relativePath).lastPathComponent] else { return }
        let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let request = AssetProcessRequest(source: source, sourceData: sourceData, points: shot.layers[index].maskPoints, outputDirectory: output)
        isSegmenting = true
        taskProgress = StudioTaskProgress(title: "Separating character", detail: "SAM is creating a layer mask", startedAt: .now, expectedSeconds: 45)
        Task {
            do {
                let processor = try SAM21Runtime.resolve(developmentRoot: developmentRoot).processor()
                let result = try await processor.process(request)
                let token = UUID().uuidString
                let maskName = "\(token)-mask.png"
                assets[maskName] = result.maskData
                let mask = AssetReference(name: "\(source.name) Mask", relativePath: "Assets/\(maskName)")
                let newLayer = Layer(name: "\(source.name) Cutout", kind: shot.layers[index].kind, source: source, lockPolicy: .layer, mask: mask, approval: .generated)
                shot.layers.insert(newLayer, at: index)
                selectedLayerID = newLayer.id
            } catch {
                importError = error.localizedDescription
            }
            isSegmenting = false
            taskProgress = nil
        }
    }

    private func editWithQwen(layerID: UUID) {
        guard let index = shot.layers.firstIndex(where: { $0.id == layerID }),
              let source = shot.layers[index].source,
              let sourceData = assets[URL(filePath: source.relativePath).lastPathComponent] else { return }
        let originalLayer = shot.layers[index]
        let mask = originalLayer.mask.flatMap { assets[URL(filePath: $0.relativePath).lastPathComponent] }
        let dimensions = editDimensions()
        var referenceData: [Data] = []
        var referenceInstructions: [String] = []
        if let identity = editReferencePath.flatMap({ assets[URL(filePath: $0).lastPathComponent] }) {
            referenceData.append(identity)
            referenceInstructions.append("Use image \(referenceData.count + 1) as the exact character identity reference.")
        }
        if let styleReference = approvedStyleReference,
           let data = assets[URL(filePath: styleReference.relativePath).lastPathComponent] {
            referenceData.append(data)
            referenceInstructions.append("Use image \(referenceData.count + 1) only as the drawing, line, color, and cel-shading style reference; do not copy its character or composition.")
        }
        let composition = "Create a complete \(canvas.width):\(canvas.height) canvas composition that fills the entire frame. Extend or generate the scene naturally to every edge. Do not add black bars, borders, a portrait panel, or empty margins."
        let productionStyle = "Japanese television anime production frame. Clean controlled line art with uniform line weight, flat colors, crisp shapes, restrained highlights, and simple two-step cel shading. Avoid glossy AI illustration rendering, airbrushed gradients, bloom, plastic skin, painterly texture, and excessive hair highlights."
        let styleNotes = style.dimensions.map(\.notes).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "; ")
        let projectStyle = styleNotes.isEmpty ? "" : "Project style requirements: \(styleNotes)."
        let analyzedStyle = style.profile?.promptFragment ?? ""
        let prompt = "\(referenceInstructions.joined(separator: " ")) \(composition) \(productionStyle) \(projectStyle) \(analyzedStyle) \(editPrompt)"
        let taskStart = Date.now
        let request = ImageEditRequest(sourceData: sourceData, referenceData: referenceData, maskData: mask, prompt: prompt, width: dimensions.width, height: dimensions.height, steps: editSteps, seed: editSeed, outputDirectory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)) { progress in
            Task { @MainActor in
                taskProgress = StudioTaskProgress(title: "Generating shot image", detail: progress.stage, startedAt: taskStart, expectedSeconds: editSteps <= 4 ? 240 : editSteps <= 12 ? 600 : 900, fraction: progress.fraction)
            }
        }
        isAIEditing = true
        taskProgress = StudioTaskProgress(title: "Generating shot image", detail: "Qwen is composing the scene at the Shot aspect ratio", startedAt: .now, expectedSeconds: editSteps <= 4 ? 240 : editSteps <= 12 ? 600 : 900)
        Task {
            do {
                let result = try await QwenImageEditRuntime.resolve(developmentRoot: developmentRoot).processor().edit(request)
                let name = "\(UUID().uuidString)-qwen-edit.png"
                assets[name] = result.imageData
                let edited = AssetReference(name: "\(source.name) AI Edit", relativePath: "Assets/\(name)")
                let reference = editReferencePath.flatMap { path in approvedCharacterReferences.first { $0.path == path }?.asset }
                let recipe = ImageEditRecipe(processorID: result.processorID, model: QwenImageEditRuntime.model, prompt: editPrompt, steps: editSteps, guidance: 4, seed: editSeed, reference: reference)
                let layer = Layer(name: "\(originalLayer.name) AI Edit", kind: originalLayer.kind, source: edited, lockPolicy: .layer, mask: originalLayer.mask, approval: .generated, imageEditRecipe: recipe)
                let currentIndex = shot.layers.firstIndex(where: { $0.id == layerID }) ?? 0
                shot.layers.insert(layer, at: currentIndex)
                selectedLayerID = layer.id
                editPrompt = ""
            } catch {
                importError = error.localizedDescription
            }
            isAIEditing = false
            taskProgress = nil
        }
    }

    private func editDimensions() -> (width: Int, height: Int) {
        let scale = 1024 / Double(max(canvas.width, canvas.height))
        func aligned(_ value: Int) -> Int { max(64, Int((Double(value) * scale / 16).rounded()) * 16) }
        return (aligned(canvas.width), aligned(canvas.height))
    }

    private var approvedCharacterReferences: [(path: String, label: String, asset: AssetReference)] {
        characters.flatMap { character in
            character.approvedReferences.map { ($0.relativePath, "\(character.name) · \($0.name)", $0) }
        }
    }

    private var approvedStyleReference: AssetReference? {
        style.dimensions.lazy
            .flatMap(\.references)
            .first { $0.approval == .approved }?
            .asset
    }

    private var hasVisibleSource: Bool {
        shot.layers.contains { $0.isVisible && $0.source != nil }
    }

    private var hasMotionDirection: Bool {
        !shot.motionPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasVideoRenderer: Bool {
        rendererChoices.contains { $0.id == "local.ltx-2.5-mlx" }
    }

    private var hasIdentityReference: Bool {
        !characters.flatMap(\.approvedReferences).isEmpty
    }

    private var canGenerateMotion: Bool {
        hasVisibleSource && hasMotionDirection && hasVideoRenderer
    }

    @ViewBuilder
    private func readinessRow(_ title: String, ready: Bool, detail: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ready ? .green : .orange)
            Text(title).font(.caption.weight(.medium))
            Spacer()
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func loadRecipe(_ recipe: ImageEditRecipe) {
        editPrompt = recipe.prompt
        editSteps = recipe.steps
        editSeed = recipe.seed
        editReferencePath = recipe.reference?.relativePath
    }

    private func duplicateLayer(_ id: UUID) {
        selectedLayerID = shot.duplicateLayer(id)
    }

    private func addLayer() {
        let layer = Layer(name: "Layer \(shot.layers.count + 1)", kind: .character)
        shot.layers.insert(layer, at: 0)
        selectedLayerID = layer.id
    }

    private func deleteLayer(_ id: UUID) {
        shot.removeLayer(id)
        if selectedLayerID == id { selectedLayerID = nil }
    }

    private func approve(layerID: UUID) {
        guard let index = shot.layers.firstIndex(where: { $0.id == layerID }) else { return }
        shot.layers[index].approval = .approved
        shot.layers[index].lockPolicy = .layer
    }

    private func saveLookToStyleBible(layerID: UUID) {
        guard let source = shot.layers.first(where: { $0.id == layerID })?.source else { return }
        let reference = BibleReference(asset: source, role: .style, approval: .approved, notes: "Approved Shot look")
        if !style.characterDesign.references.contains(where: { $0.asset == source }) {
            style.characterDesign.references.append(reference)
        }
        approve(layerID: layerID)
    }

    private func generateDepth(layerID: UUID) {
        guard let index = shot.layers.firstIndex(where: { $0.id == layerID }),
              let source = shot.layers[index].source,
              let sourceData = assets[URL(filePath: source.relativePath).lastPathComponent] else { return }
        let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let request = DepthProcessRequest(source: source, sourceData: sourceData, outputDirectory: output)
        isProcessingDepth = true
        taskProgress = StudioTaskProgress(title: "Analyzing depth", detail: "Depth Anything is building the depth map", startedAt: .now, expectedSeconds: 30)
        Task {
            do {
                let result = try await DepthAnythingRuntime.resolve(developmentRoot: developmentRoot).processor().processDepth(request)
                let name = "\(UUID().uuidString)-depth.png"
                assets[name] = result.depthMapData
                shot.layers[index].depth = AssetReference(name: "\(source.name) Depth", relativePath: "Assets/\(name)")
            } catch {
                importError = error.localizedDescription
            }
            isProcessingDepth = false
            taskProgress = nil
        }
    }

    private func deleteDepth(layerID: UUID) {
        guard let index = shot.layers.firstIndex(where: { $0.id == layerID }), shot.layers[index].depth != nil else { return }
        shot.layers[index].depth = nil
    }

    private func deleteTake(at index: Int) {
        guard shot.takes.indices.contains(index), shot.takes[index].status != .rendering else { return }
        if selectedTakeID == shot.takes[index].id {
            selectedTakeID = nil
            viewerMode = .edit
        }
        if comparisonTakeID == shot.takes[index].id {
            comparisonTakeID = nil
            viewerMode = .result
        }
        if let path = shot.takes[index].outputRelativePath { try? FileManager.default.removeItem(at: URL(filePath: path)) }
        shot.takes.remove(at: index)
    }

    private func retake(from index: Int, applyingFixes: Bool = false) {
        guard shot.takes.indices.contains(index),
              var plan = shot.takes[index].renderPlan,
              [.completed, .failed].contains(shot.takes[index].status) else { return }
        let parent = shot.takes[index]
        if applyingFixes, let report = parent.qualityReport {
            var fixes: [String] = []
            if !report.hasVisibleMotion(for: shot.qualityStandard) {
                fixes.append("Make the requested character action clearly visible throughout the shot, with natural secondary motion and at least one unmistakable pose change.")
            }
            if report.hasFlickerRisk(for: shot.qualityStandard) {
                fixes.append("Keep exposure, lighting, colors, line art, and background completely stable between frames without flashes or texture crawling.")
            }
            if !shot.tracks.contains(where: { $0.target == .camera }), report.hasCompositionDrift(for: shot.qualityStandard) {
                fixes.append("Lock the original framing and camera. Keep the subject, horizon, desk, walls, and background landmarks in their original screen positions.")
            }
            if report.hasSubjectDrift(for: shot.qualityStandard) {
                fixes.append("Preserve the exact face, eye spacing, hairstyle silhouette, costume construction, colors, and body proportions in every frame.")
            }
            if parent.identityReport?.suggestsReview == true {
                fixes.append("Match the supplied character appearance exactly across the entire shot. Do not redesign facial features, hair, costume details, or proportions between poses.")
            }
            plan.motionPrompt = ([plan.motionPrompt ?? ""] + fixes).filter { !$0.isEmpty }.joined(separator: " ")
            if plan.motionQuality == .fast { plan.motionQuality = .balanced }
        }
        let number = (shot.takes.map(\.number).max() ?? 0) + 1
        let take = Take(number: number, rendererID: parent.rendererID, status: .rendering, renderPlan: plan, parentTakeID: parent.id)
        shot.takes.append(take)
        isRetaking = true
        taskProgress = StudioTaskProgress(title: "Rendering Take \(number)", detail: applyingFixes ? "Applying automatic quality fixes" : "Recreating the saved render plan", startedAt: .now, expectedSeconds: 600)
        Task {
            do {
                let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let output = support.appending(path: "RSS Studio/Renders/\(plan.projectID)/\(plan.shotID)", directoryHint: .isDirectory)
                let router = RenderRouter()
                await router.register(MetalCompositorRenderer())
                await router.register(ManifestRenderer())
                let ltx = LTXVideoRuntime.resolve(developmentRoot: developmentRoot)
                if ltx.isReady { await router.register(LTXVideoRenderer(runtime: ltx)) }
                let plugins = support.appending(path: "RSS Studio/Renderers", directoryHint: .isDirectory)
                for plugin in try RendererPluginManifest.load(from: plugins) {
                    await router.register(ExternalProcessRenderer(manifest: plugin.manifest, pluginDirectory: plugin.directory))
                }
                let rendererID = ["pending", "automatic"].contains(parent.rendererID) ? nil : parent.rendererID
                var request = RenderRequest(plan: plan, rendererID: rendererID, outputDirectory: output, assets: assets)
                let taskStart = Date.now
                request.progress = { progress in
                    Task { @MainActor in
                        taskProgress = StudioTaskProgress(title: "Rendering Take \(number)", detail: progress.stage, startedAt: taskStart, expectedSeconds: 600, fraction: progress.fraction)
                    }
                }
                let result = try await ShotEngine(router: router).render(request)
                taskProgress = StudioTaskProgress(title: "Checking Take quality", detail: "Measuring motion and frame stability", startedAt: .now, expectedSeconds: 15, fraction: 0.98)
                let report = isPlayableMovie(result.outputURL.path) ? try? await VideoQualityAnalyzer().analyze(result.outputURL) : nil
                var identity: VisualIdentityReport?
                if let source = plan.layers.first(where: { $0.source != nil })?.source,
                   let data = request.data(for: source), isPlayableMovie(result.outputURL.path) {
                    identity = try? await VisualIdentityAnalyzer().analyze(referenceData: data, videoURL: result.outputURL)
                }
                if let resultIndex = shot.takes.firstIndex(where: { $0.id == take.id }) {
                    shot.takes[resultIndex].rendererID = result.rendererID
                    shot.takes[resultIndex].status = .completed
                    shot.takes[resultIndex].outputRelativePath = result.outputURL.path
                    shot.takes[resultIndex].qualityReport = report
                    shot.takes[resultIndex].identityReport = identity
                }
            } catch {
                if let resultIndex = shot.takes.firstIndex(where: { $0.id == take.id }) {
                    shot.takes[resultIndex].status = .failed
                    shot.takes[resultIndex].notes = error.localizedDescription
                }
            }
            isRetaking = false
            taskProgress = nil
        }
    }

    private func reject(layerID: UUID) {
        guard let index = shot.layers.firstIndex(where: { $0.id == layerID }) else { return }
        shot.layers.remove(at: index)
        selectedLayerID = nil
    }

    private func analyzeTake(at index: Int) {
        guard shot.takes.indices.contains(index), let path = shot.takes[index].outputRelativePath, isPlayableMovie(path) else { return }
        let takeID = shot.takes[index].id
        taskProgress = StudioTaskProgress(title: "Checking Take quality", detail: "Measuring motion and frame stability", startedAt: .now, expectedSeconds: 15)
        Task {
            do {
                let report = try await VideoQualityAnalyzer().analyze(URL(filePath: path))
                var identity: VisualIdentityReport?
                if let source = shot.layers.first(where: { $0.isVisible && $0.source != nil })?.source,
                   let data = assets[URL(filePath: source.relativePath).lastPathComponent] {
                    identity = try? await VisualIdentityAnalyzer().analyze(referenceData: data, videoURL: URL(filePath: path))
                }
                if let current = shot.takes.firstIndex(where: { $0.id == takeID }) {
                    shot.takes[current].qualityReport = report
                    shot.takes[current].identityReport = identity
                }
            } catch { importError = error.localizedDescription }
            taskProgress = nil
        }
    }

    private func retakeRange(from index: Int, range: FrameRange) {
        guard shot.takes.indices.contains(index),
              let originalPath = shot.takes[index].outputRelativePath,
              isPlayableMovie(originalPath),
              let fullPlan = shot.takes[index].renderPlan else { return }
        let parent = shot.takes[index]
        let number = (shot.takes.map(\.number).max() ?? 0) + 1
        let take = Take(number: number, rendererID: parent.rendererID, status: .rendering, renderPlan: fullPlan, parentTakeID: parent.id, patchedRange: range)
        shot.takes.append(take)
        isRetaking = true
        taskProgress = StudioTaskProgress(title: "Partial Retake \(number)", detail: "Extracting frame \(range.start + 1)", startedAt: .now, expectedSeconds: 600, fraction: 0.02)
        Task {
            do {
                let patcher = VideoRangePatcher()
                let startFrame = try await patcher.framePNG(from: URL(filePath: originalPath), atFrame: range.start, frameRate: frameRate)
                var segmentPlan = fullPlan
                segmentPlan.frameCount = range.frameCount
                segmentPlan.audioClips = []
                segmentPlan.dialogueCues = []
                segmentPlan.constraints = []
                segmentPlan.xSheet = .init()
                segmentPlan.performanceBeats = (segmentPlan.performanceBeats ?? []).compactMap { beat in
                    guard range.start...range.end ~= beat.frame else { return nil }
                    return PerformanceBeat(frame: beat.frame - range.start, kind: beat.kind, instruction: beat.instruction)
                }
                segmentPlan.tracks = segmentPlan.tracks.map { track in
                    var shifted = track
                    shifted.keyframes = track.keyframes.filter { range.start...range.end ~= $0.frame }.map { keyframe in
                        var keyframe = keyframe
                        keyframe.frame -= range.start
                        return keyframe
                    }
                    return shifted
                }.filter { !$0.keyframes.isEmpty }
                segmentPlan.motionPrompt = "\(segmentPlan.motionPrompt ?? "") Start seamlessly from the supplied first frame and animate only this short replacement interval. Preserve continuity at both edit boundaries."
                var segmentAssets = assets
                guard let source = segmentPlan.layers.first(where: { $0.source != nil })?.source else { throw LTXRenderError.missingSource }
                segmentAssets[URL(filePath: source.relativePath).lastPathComponent] = startFrame

                let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let output = support.appending(path: "RSS Studio/Renders/\(fullPlan.projectID)/\(fullPlan.shotID)", directoryHint: .isDirectory)
                let router = RenderRouter()
                let ltx = LTXVideoRuntime.resolve(developmentRoot: developmentRoot)
                if ltx.isReady { await router.register(LTXVideoRenderer(runtime: ltx)) }
                var request = RenderRequest(plan: segmentPlan, rendererID: parent.rendererID == "local.ltx-2.5-mlx" ? parent.rendererID : nil, outputDirectory: output, assets: segmentAssets)
                let started = Date.now
                request.progress = { progress in
                    Task { @MainActor in
                        taskProgress = StudioTaskProgress(title: "Partial Retake \(number)", detail: progress.stage, startedAt: started, expectedSeconds: 600, fraction: progress.fraction * 0.85)
                    }
                }
                let segment = try await ShotEngine(router: router).render(request)
                taskProgress = StudioTaskProgress(title: "Partial Retake \(number)", detail: "Joining replacement to original Take", startedAt: started, expectedSeconds: 600, fraction: 0.9)
                let patchedURL = output.appending(path: "partial-take-\(take.id).mov")
                try await patcher.replacing(range, in: URL(filePath: originalPath), with: segment.outputURL, frameRate: frameRate, outputURL: patchedURL)
                let report = try? await VideoQualityAnalyzer().analyze(patchedURL)
                let continuity = try? await patcher.continuity(in: patchedURL, around: range, frameRate: frameRate, totalFrames: shot.frameCount)
                var identity: VisualIdentityReport?
                if let source = fullPlan.layers.first(where: { $0.source != nil })?.source,
                   let data = assets[URL(filePath: source.relativePath).lastPathComponent] {
                    identity = try? await VisualIdentityAnalyzer().analyze(referenceData: data, videoURL: patchedURL)
                }
                if let current = shot.takes.firstIndex(where: { $0.id == take.id }) {
                    shot.takes[current].status = .completed
                    shot.takes[current].outputRelativePath = patchedURL.path
                    shot.takes[current].qualityReport = report
                    shot.takes[current].patchContinuity = continuity
                    shot.takes[current].identityReport = identity
                }
            } catch {
                if let current = shot.takes.firstIndex(where: { $0.id == take.id }) {
                    shot.takes[current].status = .failed
                    shot.takes[current].notes = error.localizedDescription
                }
            }
            isRetaking = false
            taskProgress = nil
        }
    }
}

private struct PerformanceBeatEditor: View {
    @Binding var shot: Shot
    @Binding var playhead: Int
    @State private var kind = PerformanceBeatKind.gesture
    @State private var instruction = ""

    var body: some View {
        GroupBox("Performance Beats") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Place expressions and gestures at the current playhead. Natural blink, breathing, and subtle follow-through are added automatically when this list is empty.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(shot.performanceBeats.sorted { $0.frame < $1.frame }) { beat in
                    HStack {
                        Text("F\(beat.frame)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Label(beat.instruction, systemImage: icon(for: beat.kind)).lineLimit(2)
                        Spacer()
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            shot.performanceBeats.removeAll { $0.id == beat.id }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    Picker("Beat", selection: $kind) {
                        Text("Blink").tag(PerformanceBeatKind.blink)
                        Text("Expression").tag(PerformanceBeatKind.expression)
                        Text("Eye Line").tag(PerformanceBeatKind.gaze)
                        Text("Gesture").tag(PerformanceBeatKind.gesture)
                        Text("Hair / Clothes").tag(PerformanceBeatKind.secondaryMotion)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    TextField("What happens at frame \(playhead)?", text: $instruction)
                    Button("Add", systemImage: "plus", action: add)
                        .disabled(instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                HStack {
                    Button("Natural Blink") { addQuick(.blink, "closes and reopens both eyes naturally once") }
                    Button("Small Hand Wave") { addQuick(.gesture, "raises one hand and gives a small restrained wave") }
                    Button("Look Aside") { addQuick(.gaze, "briefly shifts the eyes to the side, then returns") }
                }
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
    }

    private func add() {
        addQuick(kind, instruction.trimmingCharacters(in: .whitespacesAndNewlines))
        instruction = ""
    }

    private func addQuick(_ kind: PerformanceBeatKind, _ instruction: String) {
        shot.performanceBeats.append(PerformanceBeat(frame: playhead, kind: kind, instruction: instruction))
        shot.performanceBeats.sort { $0.frame < $1.frame }
    }

    private func icon(for kind: PerformanceBeatKind) -> String {
        switch kind {
        case .blink: "eye"
        case .expression: "face.smiling"
        case .gaze: "eyes"
        case .gesture: "hand.wave"
        case .secondaryMotion: "wind"
        }
    }
}

private struct MotionDirectionEditor: View {
    @Binding var shot: Shot

    var body: some View {
        GroupBox("Direction") {
            VStack(alignment: .leading, spacing: 9) {
                TextField("Describe the main action in this shot", text: $shot.motionPrompt, axis: .vertical)
                    .lineLimit(2...5)
                HStack {
                    Text("Keep it concrete: subject, action, speed, and emotion.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu("Use Preset", systemImage: "sparkles") {
                        Button("Quiet Acting") {
                            apply("The character holds the pose with restrained breathing, a natural blink, and a very small change in expression. No walking or body translation.", beats: [])
                        }
                        Button("Conversational Acting") {
                            apply("The character speaks with subtle facial acting and restrained upper-body movement while staying planted in place.", beats: [
                                PerformanceBeat(frame: shot.frameCount / 3, kind: .blink, instruction: "blinks once naturally"),
                                PerformanceBeat(frame: shot.frameCount * 2 / 3, kind: .gesture, instruction: "makes one small conversational hand gesture")
                            ])
                        }
                        Button("Emotional Reaction") {
                            apply("The character reacts emotionally in place: the expression changes first, followed by a small head and shoulder response.", beats: [
                                PerformanceBeat(frame: shot.frameCount / 3, kind: .expression, instruction: "the expression clearly changes"),
                                PerformanceBeat(frame: shot.frameCount / 2, kind: .secondaryMotion, instruction: "hair and clothing settle after the reaction")
                            ])
                        }
                        Button("Walk Cycle") {
                            apply("The character walks forward at a steady natural pace with alternating arm swing and stable body proportions.", beats: [
                                PerformanceBeat(frame: shot.frameCount / 2, kind: .blink, instruction: "blinks briefly without interrupting the walk")
                            ])
                        }
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private func apply(_ direction: String, beats: [PerformanceBeat]) {
        shot.motionPrompt = direction
        shot.performanceBeats = beats
    }
}

private struct DialogueEditor: View {
    @Binding var shot: Shot
    let characters: [CharacterBible]
    let frame: Int
    @State private var text = ""
    @State private var characterID: UUID?
    @State private var audioClipID: UUID?

    var body: some View {
        GroupBox("Dialogue / Lip Sync") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Picker("Speaker", selection: $characterID) {
                        Text("Unassigned").tag(UUID?.none)
                        ForEach(characters) { Text($0.name).tag(Optional($0.id)) }
                    }
                    TextField("Dialogue", text: $text).textFieldStyle(.roundedBorder)
                    Picker("Audio", selection: $audioClipID) {
                        Text("No audio").tag(UUID?.none)
                        ForEach(shot.audioClips) { Text($0.name).tag(Optional($0.id)) }
                    }
                    Button("Add Cue", systemImage: "captions.bubble") { addCue() }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ForEach(shot.dialogueCues) { cue in
                    HStack {
                        Text(speakerName(cue.characterID)).font(.caption).bold()
                        Text(cue.text).lineLimit(1)
                        Spacer()
                        Text("F\(cue.startFrame + 1)–\(cue.endFrame + 1)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        Text("\(cue.visemes.count) visemes").font(.caption).foregroundStyle(.secondary)
                        Menu("Add Viseme", systemImage: "plus") {
                            ForEach(["A", "E", "I", "O", "U", "M"], id: \.self) { shape in
                                Button(shape) { setViseme(cue.id, shape: shape) }
                            }
                            Divider()
                            Button("Clear All", role: .destructive) { clearVisemes(cue.id) }
                        }
                        .labelStyle(.iconOnly)
                        Button("Generate Visemes", systemImage: "mouth") { generateVisemes(cue.id) }
                            .labelStyle(.iconOnly)
                        Button("Delete", systemImage: "trash", role: .destructive) { shot.dialogueCues.removeAll { $0.id == cue.id } }
                            .labelStyle(.iconOnly)
                    }
                }
            }
        }
        .padding(8)
    }

    private func addCue() {
        let linkedClip = shot.audioClips.first { $0.id == audioClipID }
        let end = min(linkedClip.map { $0.startFrame + $0.frameCount - 1 } ?? (frame + 23), shot.frameCount - 1)
        shot.dialogueCues.append(DialogueCue(characterID: characterID, text: text, startFrame: frame, endFrame: max(frame, end), audioClipID: audioClipID))
        text = ""
    }

    private func speakerName(_ id: UUID?) -> String {
        characters.first { $0.id == id }?.name ?? "Unassigned"
    }

    private func generateVisemes(_ id: UUID) {
        guard let index = shot.dialogueCues.firstIndex(where: { $0.id == id }) else { return }
        let cue = shot.dialogueCues[index]
        Task {
            let visemes = (try? await TextVisemeProcessor().visemes(for: cue)) ?? []
            guard let current = shot.dialogueCues.firstIndex(where: { $0.id == id }) else { return }
            shot.dialogueCues[current].visemes = visemes
        }
    }

    private func setViseme(_ id: UUID, shape: String) {
        guard let index = shot.dialogueCues.firstIndex(where: { $0.id == id }) else { return }
        let targetFrame = min(max(frame, shot.dialogueCues[index].startFrame), shot.dialogueCues[index].endFrame)
        shot.dialogueCues[index].visemes.removeAll { $0.frame == targetFrame }
        shot.dialogueCues[index].visemes.append(VisemeCue(frame: targetFrame, shape: shape))
        shot.dialogueCues[index].visemes.sort { $0.frame < $1.frame }
    }

    private func clearVisemes(_ id: UUID) {
        guard let index = shot.dialogueCues.firstIndex(where: { $0.id == id }) else { return }
        shot.dialogueCues[index].visemes = []
    }
}

private struct AudioClipEditor: View {
    @Binding var shot: Shot

    var body: some View {
        GroupBox("Audio") {
            if shot.audioClips.isEmpty {
                Text("Import dialogue, ambience, or effects from the toolbar.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach($shot.audioClips) { $clip in
                    HStack {
                        Button { clip.isMuted.toggle() } label: {
                            Image(systemName: clip.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        }.buttonStyle(.plain)
                        TextField("Clip Name", text: $clip.name).textFieldStyle(.plain)
                        Stepper("Start F\(clip.startFrame + 1)", value: $clip.startFrame, in: 0...max(shot.frameCount - 1, 0))
                        Stepper("\(clip.frameCount)f", value: $clip.frameCount, in: 1...max(shot.frameCount - clip.startFrame, 1))
                        Slider(value: $clip.gain, in: 0...2).frame(width: 80)
                        Text("\(clip.gain, format: .number.precision(.fractionLength(1)))×").monospacedDigit().frame(width: 32)
                        Button("Delete", systemImage: "trash", role: .destructive) { shot.audioClips.removeAll { $0.id == clip.id } }
                            .labelStyle(.iconOnly)
                    }
                }
            }
        }
        .padding(8)
    }
}

private struct InteractionEditor: View {
    @Binding var shot: Shot
    let frame: Int
    @State private var subjectID: UUID?
    @State private var objectID: UUID?
    @State private var subjectAnchor = "hand"
    @State private var objectAnchor = "handle"

    var body: some View {
        GroupBox("Interaction Constraints") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Picker("Subject", selection: $subjectID) {
                        Text("Subject").tag(UUID?.none)
                        ForEach(shot.layers) { Text($0.name).tag(Optional($0.id)) }
                    }
                    TextField("Anchor", text: $subjectAnchor).textFieldStyle(.roundedBorder)
                    Picker("Object", selection: $objectID) {
                        Text("Object").tag(UUID?.none)
                        ForEach(shot.layers) { Text($0.name).tag(Optional($0.id)) }
                    }
                    TextField("Anchor", text: $objectAnchor).textFieldStyle(.roundedBorder)
                    Button("Add Contact", systemImage: "link") { addConstraint() }
                        .disabled(subjectID == nil || objectID == nil || subjectID == objectID)
                }
                ForEach(shot.constraints) { constraint in
                    HStack {
                        Text(description(for: constraint)).font(.caption)
                        Spacer()
                        Toggle("Maintain", isOn: binding(for: constraint.id)).labelsHidden()
                        Button("Delete", systemImage: "xmark.circle") { shot.constraints.removeAll { $0.id == constraint.id } }
                            .labelStyle(.iconOnly).buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(8)
    }

    private func addConstraint() {
        guard let subjectID, let objectID, subjectID != objectID else { return }
        shot.constraints.append(InteractionConstraint(
            subjectLayerID: subjectID,
            subjectAnchor: subjectAnchor,
            objectLayerID: objectID,
            objectAnchor: objectAnchor,
            startFrame: frame,
            endFrame: min(frame + 11, shot.frameCount - 1)
        ))
    }

    private func binding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { shot.constraints.first(where: { $0.id == id })?.maintainsContact ?? false },
            set: { value in
                if let index = shot.constraints.firstIndex(where: { $0.id == id }) { shot.constraints[index].maintainsContact = value }
            }
        )
    }

    private func description(for constraint: InteractionConstraint) -> String {
        let subject = shot.layers.first { $0.id == constraint.subjectLayerID }?.name ?? "Missing"
        let object = shot.layers.first { $0.id == constraint.objectLayerID }?.name ?? "Missing"
        return "\(subject).\(constraint.subjectAnchor) → \(object).\(constraint.objectAnchor) · F\(constraint.startFrame + 1)–\(constraint.endFrame + 1)"
    }
}

private struct TakeRow: View {
    @Binding var take: Take
    let isSelected: Bool
    let preview: () -> Void
    let compare: () -> Void
    let promote: () -> Void
    let retake: () -> Void
    let retry: () -> Void
    let improve: () -> Void
    let patch: () -> Void
    let analyze: () -> Void
    let delete: () -> Void
    let isRetaking: Bool
    let qualityStandard: TakeQualityStandard
    let allowsCompositionChange: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: isSelected ? "play.circle.fill" : take.isPromoted ? "star.fill" : statusIcon)
                    .font(.title3)
                    .foregroundStyle(isSelected ? .blue : take.isPromoted ? .yellow : .secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Take \(take.number)").font(.headline)
                        if take.isPromoted {
                            Text("SELECTED").font(.caption2.bold()).foregroundStyle(.yellow)
                        }
                    }
                    Text("\(rendererName) · \(take.status.rawValue.capitalized)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if take.status == .completed, let path = take.outputRelativePath {
                    if isPlayableMovie(path) {
                        Button("Review", systemImage: "play.fill") { preview() }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button("Open", systemImage: "doc") { NSWorkspace.shared.open(URL(filePath: path)) }
                    }
                }
                if take.status == .failed {
                    Button("Retry", systemImage: "arrow.clockwise") { retry() }
                        .disabled(take.renderPlan == nil || isRetaking)
                }
                Menu {
                    if take.status == .completed, let path = take.outputRelativePath {
                        if isPlayableMovie(path) {
                            Button("Compare with Current", systemImage: "rectangle.split.2x1", action: compare)
                                .disabled(isSelected)
                        }
                        Button("Show in Finder", systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)]) }
                        Button("Use as Selected Take", systemImage: "star", action: promote)
                            .disabled(take.isPromoted)
                        Button("Create Variation", systemImage: "arrow.clockwise", action: retake)
                            .disabled(take.renderPlan == nil || isRetaking)
                        Button("Retake Selected Range", systemImage: "timeline.selection", action: patch)
                            .disabled(take.renderPlan == nil || isRetaking)
                        Button("Analyze Motion", systemImage: "waveform.path.ecg", action: analyze)
                    }
                    Divider()
                    Button("Delete Take", systemImage: "trash", role: .destructive, action: delete)
                        .disabled(take.status == .rendering)
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .help("More Take actions")
            }
            TextField("Take notes", text: $take.notes)
                .textFieldStyle(.roundedBorder)
            if let plan = take.renderPlan {
                Text("\(plan.quality.rawValue.capitalized) · \((plan.motionQuality ?? .balanced).rawValue.capitalized) · seed \(plan.motionSeed ?? 0) · \(plan.frameCount) frames · \(plan.layers.count) layers")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if take.rendererID == "local.metal-compositor",
               take.renderPlan?.motionPrompt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
                Label("Static layer preview — motion was not generated", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(.orange)
            } else if take.rendererID == "local.ltx-2.5-mlx", take.status == .completed {
                Label("Generated motion Take", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(.green)
            }
            if let report = take.qualityReport {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        qualityLabel(report.hasVisibleMotion(for: qualityStandard), good: "Motion detected", bad: "Mostly still", goodIcon: "figure.walk.motion", badIcon: "pause.circle.fill")
                        qualityLabel(!report.hasFlickerRisk(for: qualityStandard), good: "Stable brightness", bad: "Flicker risk", goodIcon: "sun.max.fill", badIcon: "bolt.trianglebadge.exclamationmark.fill")
                    }
                    HStack(spacing: 12) {
                        if allowsCompositionChange {
                            Label("Directed camera", systemImage: "camera.fill").foregroundStyle(.secondary)
                        } else {
                            qualityLabel(!report.hasCompositionDrift(for: qualityStandard), good: "Framing stable", bad: "Framing drift", goodIcon: "viewfinder", badIcon: "rectangle.badge.exclamationmark")
                        }
                        qualityLabel(!report.hasSubjectDrift(for: qualityStandard), good: "Subject stable", bad: "Subject drift", goodIcon: "person.crop.rectangle", badIcon: "person.crop.rectangle.badge.exclamationmark")
                        Spacer()
                        Text("Still \(Int((report.stillFrameRatio * 100).rounded()))%").foregroundStyle(.secondary)
                    }
                }
                .font(.caption.weight(.medium))
                if (!report.passes(qualityStandard, allowsCompositionChange: allowsCompositionChange) || take.identityReport?.suggestsReview == true), take.renderPlan != nil {
                    Button("Improve & Create New Take", systemImage: "wand.and.stars", action: improve)
                        .buttonStyle(.borderedProminent)
                        .disabled(isRetaking)
                }
                if let count = report.issueFrames?.count, count > 0 {
                    Label("\(count) timeline issue markers", systemImage: "exclamationmark.diamond.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            if take.parentTakeID != nil {
                Label("Derived from an earlier take", systemImage: "arrow.triangle.branch")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let range = take.patchedRange {
                Label("Replaced F\(range.start + 1)–F\(range.end + 1)", systemImage: "timeline.selection")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let continuity = take.patchContinuity {
                Label(continuity.hasVisibleSeam ? "Edit boundary may jump" : "Edit boundaries stable", systemImage: continuity.hasVisibleSeam ? "waveform.path.badge.exclamationmark" : "checkmark.seal.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(continuity.hasVisibleSeam ? .orange : .green)
            }
            if let identity = take.identityReport {
                Label(identity.suggestsReview ? "Character consistency: review suggested" : "Character consistency: stable", systemImage: identity.suggestsReview ? "person.crop.circle.badge.exclamationmark" : "person.crop.circle.badge.checkmark")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(identity.suggestsReview ? .orange : .green)
            }
        }
        .padding(12)
        .background(isSelected ? Color.accentColor.opacity(0.10) : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSelected ? Color.accentColor.opacity(0.5) : Color(nsColor: .separatorColor)))
    }

    private var rendererName: String {
        switch take.rendererID {
        case "local.ltx-2.5-mlx": "LTX 2.5"
        case "local.metal-compositor": "Layer Preview"
        case "local.manifest": "Render Plan"
        case "automatic", "pending": "Automatic"
        default: take.rendererID
        }
    }

    @ViewBuilder
    private func qualityLabel(_ passes: Bool, good: String, bad: String, goodIcon: String, badIcon: String) -> some View {
        Label(passes ? good : bad, systemImage: passes ? goodIcon : badIcon)
            .foregroundStyle(passes ? .green : .orange)
    }

    private var statusIcon: String {
        switch take.status {
        case .queued: "clock"
        case .rendering: "hourglass"
        case .completed: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        }
    }
}

private struct ResultPlayerView: View {
    let url: URL
    let frameRate: FrameRate
    let frameCount: Int
    @Binding var playhead: Int
    var synchronizesPlayhead = true

    var body: some View {
        VStack(spacing: 0) {
            NativeVideoPlayer(url: url, frameRate: frameRate, frameCount: frameCount, playhead: $playhead, synchronizesPlayhead: synchronizesPlayhead)
                .background(Color.black)
            HStack {
                Text(url.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("Show in Finder", systemImage: "folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
            .padding(8)
            .background(.bar)
        }
    }
}

private struct NativeVideoPlayer: NSViewRepresentable {
    let url: URL
    let frameRate: FrameRate
    let frameCount: Int
    @Binding var playhead: Int
    let synchronizesPlayhead: Bool

    @MainActor final class Coordinator {
        var playhead: Binding<Int>
        var observer: Any?

        init(playhead: Binding<Int>) { self.playhead = playhead }
    }

    func makeCoordinator() -> Coordinator { Coordinator(playhead: $playhead) }

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        view.player = AVPlayer(url: url)
        if synchronizesPlayhead, let player = view.player {
            let coordinator = context.coordinator
            let framesPerSecond = frameRate.value
            let lastFrame = frameCount - 1
            context.coordinator.observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1 / frameRate.value, preferredTimescale: 600), queue: .main) { time in
                let frame = min(max(Int((time.seconds * framesPerSecond).rounded(.down)), 0), lastFrame)
                Task { @MainActor in
                    if coordinator.playhead.wrappedValue != frame { coordinator.playhead.wrappedValue = frame }
                }
            }
        }
        view.player?.play()
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        context.coordinator.playhead = $playhead
        guard synchronizesPlayhead, let player = view.player else { return }
        let currentFrame = Int((player.currentTime().seconds * frameRate.value).rounded(.down))
        if abs(currentFrame - playhead) > 1 {
            player.seek(to: CMTime(seconds: Double(playhead) / frameRate.value, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: Coordinator) {
        if let observer = coordinator.observer { view.player?.removeTimeObserver(observer) }
        view.player?.pause()
        view.player = nil
    }
}

private func isPlayableMovie(_ path: String) -> Bool {
    ["mov", "mp4", "m4v"].contains(URL(filePath: path).pathExtension.lowercased())
}

private struct CameraKeyframeEditor: View {
    @Binding var shot: Shot
    let frame: Int
    @State private var x = 0.0
    @State private var y = 0.0
    @State private var zoom = 1.0
    @State private var rotation = 0.0
    @State private var interpolation = Interpolation.easeInOut

    var body: some View {
        GroupBox("Camera • F\(frame + 1)") {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                    cameraField("Pan X", $x)
                    cameraField("Pan Y", $y)
                    cameraField("Zoom", $zoom)
                    cameraField("Rotation", $rotation)
                }
                HStack {
                    interpolationPicker
                    Button("Set Camera Keyframe", systemImage: "camera.aperture") { setKeyframe() }
                    Button("Delete", systemImage: "diamond.slash", role: .destructive) { deleteKeyframe() }
                        .disabled(!hasKeyframe)
                }
            }
        }
        .padding(8)
        .onAppear(perform: loadValues)
    }

    private func cameraField(_ title: String, _ value: Binding<Double>) -> some View {
        TextField(title, value: value, format: .number.precision(.fractionLength(0...2)))
            .textFieldStyle(.roundedBorder)
    }

    private func loadValues() {
        let track = shot.tracks.first { $0.target == .camera }
        let values = track?.values(at: frame) ?? [:]
        x = values["x"] ?? 0
        y = values["y"] ?? 0
        zoom = values["zoom"] ?? 1
        rotation = values["rotation"] ?? 0
        interpolation = track?.keyframes.first(where: { $0.frame == frame })?.interpolation ?? .easeInOut
    }

    private func setKeyframe() {
        let values = ["x": x, "y": y, "zoom": max(zoom, 0.01), "rotation": rotation]
        if let index = shot.tracks.firstIndex(where: { $0.target == .camera }) {
            shot.tracks[index].setKeyframe(Keyframe(frame: frame, values: values, interpolation: interpolation))
        } else {
            shot.tracks.append(Track(name: "Camera", target: .camera, keyframes: [Keyframe(frame: frame, values: values, interpolation: interpolation)]))
        }
    }

    private var hasKeyframe: Bool { shot.tracks.first { $0.target == .camera }?.keyframes.contains { $0.frame == frame } == true }

    private var interpolationPicker: some View {
        Picker("Interpolation", selection: $interpolation) {
            ForEach(Interpolation.allCases, id: \.self) { Text($0.label).tag($0) }
        }.labelsHidden().frame(width: 90)
    }

    private func deleteKeyframe() {
        if let index = shot.tracks.firstIndex(where: { $0.target == .camera }) { shot.tracks[index].removeKeyframe(at: frame) }
    }
}

private struct RendererChoice: Identifiable {
    let id: String
    let name: String

    static let metal = RendererChoice(id: "local.metal-compositor", name: "Metal Layer Compositor")
    static let manifest = RendererChoice(id: "local.manifest", name: "Manifest Preview")
    static let ltx = RendererChoice(id: "local.ltx-2.5-mlx", name: "LTX 2.5 MLX")

    static func installed() -> [RendererChoice] {
        var choices = [metal, manifest]
        if LTXVideoRuntime.resolve(developmentRoot: developmentRoot).isReady { choices.append(ltx) }
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return choices }
        let directory = support.appending(path: "RSS Studio/Renderers", directoryHint: .isDirectory)
        if let plugins = try? RendererPluginManifest.load(from: directory) {
            choices += plugins.map { RendererChoice(id: $0.manifest.id, name: $0.manifest.displayName) }
        }
        return choices
    }
}

private struct LayerTransformEditor: View {
    @Binding var shot: Shot
    let layerID: UUID
    let frame: Int
    @State private var x = 0.0
    @State private var y = 0.0
    @State private var scale = 1.0
    @State private var rotation = 0.0
    @State private var opacity = 1.0
    @State private var interpolation = Interpolation.easeInOut

    var body: some View {
        GroupBox("Transform • F\(frame + 1)") {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                    numberField("X", $x)
                    numberField("Y", $y)
                    numberField("Scale", $scale)
                    numberField("Rotation", $rotation)
                    numberField("Opacity", $opacity)
                }
                HStack {
                    Picker("Interpolation", selection: $interpolation) {
                        ForEach(Interpolation.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Button("Set Keyframe", systemImage: "diamond.fill") { setKeyframe() }
                    Button("Delete", systemImage: "diamond.slash", role: .destructive) { deleteKeyframe() }
                        .disabled(!hasKeyframe)
                }
            }
        }
        .padding(8)
        .onAppear(perform: loadValues)
    }

    private func numberField(_ title: String, _ value: Binding<Double>) -> some View {
        TextField(title, value: value, format: .number.precision(.fractionLength(0...2)))
            .textFieldStyle(.roundedBorder)
    }

    private func loadValues() {
        guard let track = shot.tracks.first(where: { if case .layer(let id) = $0.target { return id == layerID }; return false }) else { return }
        let values = track.values(at: frame)
        x = values["x"] ?? 0
        y = values["y"] ?? 0
        scale = values["scale"] ?? 1
        rotation = values["rotation"] ?? 0
        opacity = values["opacity"] ?? 1
        interpolation = track.keyframes.first(where: { $0.frame == frame })?.interpolation ?? .easeInOut
    }

    private func setKeyframe() {
        let values = ["x": x, "y": y, "scale": scale, "rotation": rotation, "opacity": min(max(opacity, 0), 1)]
        if let trackIndex = shot.tracks.firstIndex(where: { if case .layer(let id) = $0.target { return id == layerID }; return false }) {
            shot.tracks[trackIndex].setKeyframe(Keyframe(frame: frame, values: values, interpolation: interpolation))
        } else {
            shot.tracks.append(Track(name: "Transform", layerID: layerID, keyframes: [Keyframe(frame: frame, values: values, interpolation: interpolation)]))
        }
    }

    private var hasKeyframe: Bool {
        shot.tracks.first { if case .layer(let id) = $0.target { return id == layerID }; return false }?.keyframes.contains { $0.frame == frame } == true
    }

    private func deleteKeyframe() {
        if let index = shot.tracks.firstIndex(where: { if case .layer(let id) = $0.target { return id == layerID }; return false }) {
            shot.tracks[index].removeKeyframe(at: frame)
        }
    }
}

private extension Interpolation {
    var label: String {
        switch self { case .hold: "Hold"; case .linear: "Linear"; case .easeInOut: "Ease" }
    }
}

private struct CanvasPreview: View {
    @Binding var shot: Shot
    let frame: Int
    @Binding var assets: [String: Data]
    let canvas: RSSCore.Canvas
    let selectedLayerID: UUID?
    let tool: CanvasTool
    let showsDepth: Bool

    var body: some View {
        GeometryReader { geometry in
            let size = fittedSize(in: geometry.size)
            ZStack {
                Color.black
                ForEach(shot.layers.reversed()) { layer in
                    if layer.isVisible,
                       let source = shot.xSheet.drawing(for: layer.id, at: frame) ?? layer.source,
                       let data = assets[URL(filePath: source.relativePath).lastPathComponent],
                       let image = NSImage(data: data) {
                        let values = trackValues(for: layer.id)
                        LayerPreviewImage(image: image, mask: layer.mask.flatMap { assets[URL(filePath: $0.relativePath).lastPathComponent] }.flatMap(NSImage.init(data:)))
                            .scaleEffect(values["scale"] ?? 1)
                            .rotationEffect(.degrees(values["rotation"] ?? 0))
                            .offset(x: values["x"] ?? 0, y: -(values["y"] ?? 0))
                            .opacity(layer.opacity * (values["opacity"] ?? 1))
                            .scaleEffect(cameraValues["zoom"] ?? 1)
                            .rotationEffect(.degrees(cameraValues["rotation"] ?? 0))
                            .offset(x: -(cameraValues["x"] ?? 0), y: cameraValues["y"] ?? 0)
                    }
                }
                if let layer = shot.layers.first(where: { $0.id == selectedLayerID }) {
                    let imageRect = selectedImageRect(in: size) ?? CGRect(origin: .zero, size: size)
                    ForEach(layer.maskPoints) { point in
                        Circle().fill(point.label == .foreground ? .green : .red)
                            .frame(width: 12, height: 12)
                            .position(x: imageRect.minX + point.x * imageRect.width, y: imageRect.minY + point.y * imageRect.height)
                    }
                    if showsDepth,
                       let depth = layer.depth,
                       let data = assets[URL(filePath: depth.relativePath).lastPathComponent],
                       let image = NSImage(data: data) {
                        Image(nsImage: image)
                            .resizable().scaledToFit()
                            .opacity(0.72)
                            .blendMode(.screen)
                            .scaleEffect(cameraValues["zoom"] ?? 1)
                            .rotationEffect(.degrees(cameraValues["rotation"] ?? 0))
                            .offset(x: -(cameraValues["x"] ?? 0), y: cameraValues["y"] ?? 0)
                            .allowsHitTesting(false)
                    }
                }
                if !shot.layers.contains(where: { $0.source != nil }) {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled").font(.system(size: 44))
                        Text("Import an image to begin")
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .frame(width: size.width, height: size.height)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            .shadow(radius: 12)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { drag in
                guard let index = shot.layers.firstIndex(where: { $0.id == selectedLayerID }) else { return }
                let originX = (geometry.size.width - size.width) / 2
                let originY = (geometry.size.height - size.height) / 2
                let imageRect = selectedImageRect(in: size) ?? CGRect(origin: .zero, size: size)
                let normalize: (CGPoint) -> MaskPoint? = { location in
                    let local = CGPoint(x: location.x - originX, y: location.y - originY)
                    guard imageRect.contains(local) else { return nil }
                    return MaskPoint(x: (local.x - imageRect.minX) / imageRect.width, y: (local.y - imageRect.minY) / imageRect.height, label: .foreground)
                }
                switch tool {
                case .foreground, .background:
                    guard var point = normalize(drag.location) else { return }
                    point.label = tool == .foreground ? .foreground : .background
                    shot.layers[index].maskPoints.append(point)
                case .brushAdd, .brushErase:
                    guard let mask = shot.layers[index].mask,
                          let data = assets[URL(filePath: mask.relativePath).lastPathComponent],
                          let start = normalize(drag.startLocation), let end = normalize(drag.location) else { return }
                    let maskName = URL(filePath: mask.relativePath).lastPathComponent
                    if let edited = try? MaskRasterEditor().applying(points: [start, end], radius: 0.02, mode: tool == .brushAdd ? .add : .erase, to: data) { assets[maskName] = edited }
                }
            })
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func fittedSize(in available: CGSize) -> CGSize {
        let scale = min(available.width / Double(canvas.width), available.height / Double(canvas.height))
        return CGSize(width: Double(canvas.width) * scale, height: Double(canvas.height) * scale)
    }

    private func trackValues(for layerID: UUID) -> [String: Double] {
        shot.tracks.first {
            if case .layer(let id) = $0.target { return id == layerID }
            return false
        }?.values(at: frame) ?? [:]
    }

    private var cameraValues: [String: Double] {
        shot.tracks.first { $0.target == .camera }?.values(at: frame) ?? [:]
    }

    private func selectedImageRect(in size: CGSize) -> CGRect? {
        guard let layer = shot.layers.first(where: { $0.id == selectedLayerID }),
              let source = layer.source,
              let data = assets[URL(filePath: source.relativePath).lastPathComponent],
              let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(size.width / image.size.width, size.height / image.size.height)
        let fitted = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(x: (size.width - fitted.width) / 2, y: (size.height - fitted.height) / 2, width: fitted.width, height: fitted.height)
    }
}

private struct LayerPreviewImage: View {
    let image: NSImage
    let mask: NSImage?

    var body: some View {
        Image(nsImage: image).resizable().scaledToFit()
            .mask {
                if let mask { Image(nsImage: mask).resizable().scaledToFit() } else { Rectangle() }
            }
    }
}

private struct TimelineView: View {
    @Binding var shot: Shot
    let selectedLayerID: UUID?
    @Binding var playhead: Int
    let issueFrames: [Int]
    @State private var exposureLength = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("X-Sheet / Exposure").font(.headline)
            HStack {
                Slider(value: Binding(get: { Double(playhead) }, set: { playhead = Int($0.rounded()) }), in: 0...Double(max(shot.frameCount - 1, 1)), step: 1)
                Text("F\(playhead + 1)").monospacedDigit().frame(width: 48)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(0..<shot.frameCount, id: \.self) { frame in
                        ZStack {
                            Rectangle()
                                .fill(frame == playhead ? Color.orange : frame.isMultiple(of: 6) ? Color.accentColor.opacity(0.65) : Color.secondary.opacity(0.2))
                            if keyframes.contains(frame) {
                                Image(systemName: "diamond.fill").font(.system(size: 6)).foregroundStyle(.white)
                            }
                            VStack {
                                if issueFrames.contains(frame) { Capsule().fill(.red).frame(width: 6, height: 3) }
                                else if dialogueStarts.contains(frame) { Circle().fill(.cyan).frame(width: 5, height: 5) }
                                Spacer()
                                if visemeFrames.contains(frame) { Circle().fill(.pink).frame(width: 5, height: 5) }
                            }
                            .padding(.vertical, 2)
                        }
                        .frame(width: 8, height: 30)
                        .onTapGesture { playhead = frame }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Shot timeline")
                .accessibilityValue("Frame \(playhead + 1) of \(shot.frameCount)")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: playhead = min(playhead + 1, shot.frameCount - 1)
                    case .decrement: playhead = max(playhead - 1, 0)
                    @unknown default: break
                    }
                }
            }
            HStack {
                Text("\(shot.frameCount) frames").font(.caption).foregroundStyle(.secondary)
                Button("Previous Keyframe", systemImage: "chevron.left.to.line") { moveToKeyframe(forward: false) }
                    .labelStyle(.iconOnly).disabled(!keyframes.contains { $0 < playhead })
                Button("Next Keyframe", systemImage: "chevron.right.to.line") { moveToKeyframe(forward: true) }
                    .labelStyle(.iconOnly).disabled(!keyframes.contains { $0 > playhead })
                Spacer()
                Picker("Exposure", selection: $exposureLength) {
                    ForEach(1...4, id: \.self) { Text("\($0)s").tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
                Button("Set Exposure") { addExposure() }
                    .disabled(selectedLayerID == nil)
            }
            if let selectedLayerID {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(shot.xSheet.exposures.filter { $0.layerID == selectedLayerID }.sorted { $0.startFrame < $1.startFrame }) { exposure in
                            HStack(spacing: 4) {
                                Button("F\(exposure.startFrame + 1)–\(exposure.startFrame + exposure.frameCount)") { playhead = exposure.startFrame }
                                Button("Delete", systemImage: "xmark.circle") { shot.xSheet.removeExposure(exposure.id) }
                                    .labelStyle(.iconOnly).buttonStyle(.plain)
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(.quaternary, in: Capsule())
                        }
                    }
                }
            }
        }
        .padding()
    }

    private func addExposure() {
        guard let layerID = selectedLayerID,
              let source = shot.layers.first(where: { $0.id == layerID })?.source else { return }
        let count = min(exposureLength, shot.frameCount - playhead)
        shot.xSheet.setExposure(layerID: layerID, startFrame: playhead, frameCount: count, drawing: source)
    }

    private var keyframes: [Int] { shot.keyframeFrames(for: selectedLayerID) }
    private var dialogueStarts: Set<Int> { Set(shot.dialogueCues.map(\.startFrame)) }
    private var visemeFrames: Set<Int> { Set(shot.dialogueCues.flatMap(\.visemes).map(\.frame)) }

    private func moveToKeyframe(forward: Bool) {
        if forward {
            if let frame = keyframes.first(where: { $0 > playhead }) { playhead = frame }
        } else if let frame = keyframes.last(where: { $0 < playhead }) {
            playhead = frame
        }
    }
}
