import RSSCore
import AVKit
import SwiftUI
import UniformTypeIdentifiers

enum SidebarSelection: Hashable {
    case shot(UUID)
    case character(UUID)
    case location(UUID)
    case style
}

private enum CanvasTool: String, CaseIterable { case foreground, background, brushAdd, brushErase }
private enum ViewerMode: String, CaseIterable { case edit = "편집", result = "결과", compare = "비교" }
private enum InspectorTab: String, CaseIterable { case layers = "레이어", motion = "모션", audio = "오디오", generate = "생성" }
@main
struct RSSStudioApp: App {
    var body: some Scene {
        WindowGroup("RSS Studio Pro", id: "project-launch") {
            ProjectLaunchView()
        }
        .defaultSize(width: 1080, height: 700)
        .windowResizability(.contentSize)

        DocumentGroup(newDocument: RSSProjectDocument()) { file in
            EditorView(project: file.$document.project, assets: file.$document.assets)
        }
        .defaultSize(width: 1480, height: 920)
        .commands { WorkspaceCommands() }
        Settings { BackendSettingsView() }
    }
}

private struct BackendSettingsView: View {
    @State private var revision = 0
    @State private var installationTask: Task<Void, Never>?
    @State private var installationStatus: String?

    private var runtime: SAM21Runtime { SAM21Runtime.resolve(developmentRoot: developmentRoot) }
    private var depthRuntime: DepthAnythingRuntime { DepthAnythingRuntime.resolve(developmentRoot: developmentRoot) }
    private var qwenRuntime: QwenImageEditRuntime { QwenImageEditRuntime.resolve(developmentRoot: developmentRoot) }
    private var qwenHighFidelityRuntime: QwenImageEditRuntime { QwenImageEditRuntime.resolve(model: QwenImageEditRuntime.highFidelityModel, developmentRoot: developmentRoot) }
    private var ltxRuntime: LTXVideoRuntime { LTXVideoRuntime.resolve(developmentRoot: developmentRoot) }
    private var finishingRuntime: RealESRGANMLXRuntime { RealESRGANMLXRuntime.resolve(developmentRoot: developmentRoot) }
    private var supportURL: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "RSS Studio/Backends") }

    var body: some View {
        Form {
            LabeledContent("SAM 2.1 MLX") {
                Label(runtime.isReady ? "준비됨" : "설정 필요", systemImage: runtime.isReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(runtime.isReady ? .green : .orange)
            }
            if !runtime.isReady {
                Text("누락: \(runtime.missingComponents.joined(separator: ", "))")
                    .foregroundStyle(.secondary)
            }
            LabeledContent("가중치", value: runtime.weightsURL.path)
                .textSelection(.enabled)
            Divider()
            LabeledContent("Depth Anything V2 Core ML") {
                Label(depthRuntime.isReady ? "모델 준비됨" : "모델 필요", systemImage: depthRuntime.isReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(depthRuntime.isReady ? .green : .orange)
            }
            LabeledContent("모델", value: depthRuntime.modelURL.path)
                .textSelection(.enabled)
            Divider()
            LabeledContent("Qwen Image Edit · 4-bit") {
                Label(qwenRuntime.isReady ? "준비됨" : qwenRuntime.isRuntimeReady ? "모델 다운로드 중" : "설정 필요", systemImage: qwenRuntime.isReady ? "checkmark.circle.fill" : "arrow.down.circle")
                    .foregroundStyle(qwenRuntime.isReady ? .green : .orange)
            }
            LabeledContent("Qwen Image Edit · 8-bit Final") {
                Label(qwenHighFidelityRuntime.isReady ? "준비됨" : qwenHighFidelityRuntime.isRuntimeReady ? "모델 필요" : "설정 필요", systemImage: qwenHighFidelityRuntime.isReady ? "checkmark.circle.fill" : "arrow.down.circle")
                    .foregroundStyle(qwenHighFidelityRuntime.isReady ? .green : .orange)
            }
            Divider()
            LabeledContent("LTX 2.5 MLX") {
                Label(ltxRuntime.isReady ? "준비됨" : "모델 다운로드 중", systemImage: ltxRuntime.isReady ? "checkmark.circle.fill" : "arrow.down.circle")
                    .foregroundStyle(ltxRuntime.isReady ? .green : .orange)
            }
            Divider()
            LabeledContent("애니 영상 Final 마감") {
                Label(finishingRuntime.isReady ? "Real-ESRGAN MLX 준비됨" : "기본 확대 사용", systemImage: finishingRuntime.isReady ? "sparkles" : "arrow.up.left.and.arrow.down.right")
                    .foregroundStyle(finishingRuntime.isReady ? StudioTheme.ice : .secondary)
            }
            if !finishingRuntime.isReady {
                Text("누락: \(finishingRuntime.missingComponents.joined(separator: ", "))")
                    .foregroundStyle(.secondary)
                Button("애니 영상 마감 설치", systemImage: "arrow.down.circle", action: installFinisher)
                    .disabled(installationTask != nil)
            }
            if let installationStatus {
                HStack(spacing: 10) {
                    if installationTask != nil { ProgressView().controlSize(.small) }
                    Text(installationStatus).font(.caption).foregroundStyle(.secondary)
                }
            }
            Divider()
            HStack {
                Button("상태 새로고침", systemImage: "arrow.clockwise") { revision += 1 }
                Button("백엔드 폴더 열기", systemImage: "folder") {
                    try? FileManager.default.createDirectory(at: supportURL, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(supportURL)
                }
                Spacer()
            }
        }
        .id(revision)
        .formStyle(.grouped)
        .frame(width: 620, height: 520)
        .padding()
        .onDisappear { installationTask?.cancel() }
    }

    private func installFinisher() {
        guard let script = Bundle.module.url(forResource: "RealESRGANMLXSetup", withExtension: "sh") else {
            installationStatus = "설치 파일을 찾지 못했습니다."
            return
        }
        installationStatus = "MLX 실행 환경과 애니 영상 모델을 설치하는 중…"
        installationTask = Task {
            do {
                try await BackendSetupRunner.run(scriptURL: script)
                installationStatus = "설치가 완료되었습니다."
                revision += 1
            } catch is CancellationError {
                installationStatus = "설치를 취소했습니다."
            } catch {
                installationStatus = error.localizedDescription
            }
            installationTask = nil
        }
    }
}

private let developmentRoot = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func configuredLTXRenderer(runtime: LTXVideoRuntime) -> LTXVideoRenderer {
    let finishingRuntime = RealESRGANMLXRuntime.resolve(developmentRoot: developmentRoot)
    let finisher: any VideoFinisher = finishingRuntime.isReady
        ? RealESRGANMLXVideoFinisher(runtime: finishingRuntime)
        : LanczosVideoFinisher(ffmpegURL: runtime.ffmpegURL)
    return LTXVideoRenderer(runtime: runtime, finalFinisher: finisher)
}

private func finisherName(_ id: String) -> String {
    switch id {
    case "local.realesrgan-mlx.animevideo": "Real-ESRGAN MLX · 애니 영상 복원"
    case "builtin.lanczos": "Lanczos 1080p 출력"
    default: id
    }
}

private struct EditorView: View {
    @Binding var project: RSSProject
    @Binding var assets: [String: Data]
    @State private var selection: SidebarSelection?
    @State private var selectedLayerID: UUID?
    @State private var playhead = 0
    @State private var canvasTool = CanvasTool.foreground
    @State private var showsDepth = false
    @State private var isMaskEditing = false
    @State private var maskSnapshot: [UUID: Layer] = [:]
    @State private var renderStatus = "준비"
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
    @State private var activityHistory: [StudioActivityEntry] = []

    private var selectedShotIndex: Int? {
        guard case .shot(let id) = selection else { return nil }
        return project.shots.firstIndex { $0.id == id }
    }

    var body: some View {
        GeometryReader { geometry in
        let availableWidth = max(0, geometry.size.width)
        let availableHeight = max(0, geometry.size.height)
        VStack(spacing: 0) {
            StudioWorkspaceBar(
                projectName: project.name,
                workspace: $workspace,
                activeTask: activeTask,
                history: activityHistory,
                showSettings: { showsProjectSettings = true },
                cancel: { renderTask?.cancel() }
            )
            Divider().frame(height: 1)
            workspaceContent
                .frame(width: availableWidth, height: max(0, availableHeight - 72), alignment: .topLeading)
                .clipped()
                .disabled(activeTask != nil && workspace != .review)
            Divider().frame(height: 1)
            StudioStatusBar(activeTask: activeTask, status: renderStatus, cancel: { renderTask?.cancel() })
        }
        .frame(width: availableWidth, height: availableHeight, alignment: .top)
        }
        .frame(minWidth: 1200, maxWidth: .infinity, minHeight: 760, maxHeight: .infinity, alignment: .top)
        .tint(StudioTheme.accent)
        .preferredColorScheme(.dark)
        .focusedSceneValue(\.workspaceSelection, $workspace)
        .background {
            ZStack {
                StudioTheme.background
                StudioTheme.prismSubtle.opacity(0.28)
            }
        }
        .background(WorkspaceWindowFitter())
        .onChange(of: activeTask) { old, new in
            if let old, new == nil {
                activityHistory.append(StudioActivityEntry(task: old, outcome: renderStatus == "준비" ? "완료됨 — 작업 결과를 확인하세요" : renderStatus))
                if activityHistory.count > 30 { activityHistory.removeFirst() }
            }
        }
        .onAppear { selection = selection ?? project.shots.first.map { .shot($0.id) } }
        .onDisappear {
            renderTask?.cancel()
            renderTask = nil
        }
        .onChange(of: selection) {
            isPlaying = false
            isMaskEditing = false
            playhead = 0
            if let index = selectedShotIndex {
                if !project.shots[index].layers.contains(where: { $0.id == selectedLayerID }) {
                    selectedLayerID = project.shots[index].layers.first?.id
                }
            } else {
                selectedLayerID = nil
            }
            if let index = selectedShotIndex, project.shots[index].takes.contains(where: { $0.id == selectedTakeID }) {
                viewerMode = .result
            } else {
                selectedTakeID = nil
                viewerMode = .edit
            }
            comparisonTakeID = nil
        }
        .onChange(of: workspace) {
            switch workspace {
            case .project:
                selection = project.characters.first.map { .character($0.id) }
                    ?? project.locations.first.map { .location($0.id) }
                    ?? .style
            case .board, .shot, .edit, .review:
                if selectedShotIndex == nil { selection = project.shots.first.map { .shot($0.id) } }
                if workspace == .review { viewerMode = .result }
            case .train, .deliver:
                break
            }
        }
        .alert("프로젝트 검사", isPresented: Binding(get: { projectCheckReport != nil }, set: { if !$0 { projectCheckReport = nil } })) {
            Button("확인") { projectCheckReport = nil }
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
            BoardWorkspace(project: $project, assets: $assets, selection: $selection, addShot: addShot, duplicateShot: duplicateShot, deleteShot: deleteShot) {
                workspace = .shot
            }
        case .shot:
            shotWorkspace
        case .review:
            reviewWorkspace
        case .edit:
            EditWorkspace(project: $project, selection: $selection, selectedTakeID: $selectedTakeID) {
                workspace = .shot
                viewerMode = .result
            }
        case .deliver:
            DeliverWorkspace(project: project, isBusy: isRendering, check: checkProject, exportMovie: exportSequence, exportSubtitles: exportSubtitles)
        case .train:
            TrainingWorkspace(developmentRoot: developmentRoot, activeTask: $activeTask, operationTask: $renderTask, status: $renderStatus)
        }
    }

    private var shotWorkspace: some View {
        HSplitView {
            VStack(spacing: 0) {
                Picker("샷", selection: $selection) {
                    Text("샷 선택").tag(SidebarSelection?.none)
                    ForEach(project.shots) { shot in
                        Text(shot.name).tag(Optional(SidebarSelection.shot(shot.id)))
                    }
                }.padding(10)
                Divider()
                if let index = selectedShotIndex {
                    ShotContentSidebar(
                        shot: shotBinding(project.shots[index]), assets: $assets,
                        selectedLayerID: $selectedLayerID,
                        references: project.characters.flatMap(\.references) + project.locations.flatMap(\.references)
                    )
                }
            }
            .frame(minWidth: 190, idealWidth: 230, maxWidth: 300, maxHeight: .infinity)
        
            VSplitView {
                content
                    .frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                if let index = selectedShotIndex {
                    ShotBottomEditor(
                        shot: shotBinding(project.shots[index]),
                        selectedLayerID: selectedLayerID,
                        playhead: $playhead,
                        issueFrames: project.shots[index].takes.first(where: { $0.id == selectedTakeID })?.qualityReport?.issueFrames ?? []
                    )
                    .frame(minHeight: 180, idealHeight: 280, maxHeight: 400)
                    .background(Color(nsColor: .controlBackgroundColor))
                }
            }
            .frame(minWidth: 420, idealWidth: 820, maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 10) {
                    Picker("뷰어", selection: $viewerMode) {
                        ForEach(ViewerMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 200)
                    Button(isPlaying ? "정지" : "재생", systemImage: isPlaying ? "stop.fill" : "play.fill") { togglePlayback() }
                        .disabled(viewerMode != .edit)
                    Button("이전 프레임", systemImage: "backward.frame") { playhead = max(0, playhead - 1) }.labelStyle(.iconOnly).help("이전 프레임")
                    Button("다음 프레임", systemImage: "forward.frame") {
                        if let index = selectedShotIndex { playhead = min(project.shots[index].frameCount - 1, playhead + 1) }
                    }.labelStyle(.iconOnly).help("다음 프레임")
                    Text("F\(playhead + 1)").monospacedDigit()
                    Spacer()
                }
                .font(.system(size: 11))
                .controlSize(.small)
                .padding(8)
                .background(StudioTheme.panel)
                .overlay(alignment: .bottom) { StudioTheme.prism.opacity(0.45).frame(height: 1) }
            }
        
            Group {
                if let index = selectedShotIndex {
                    LayerInspector(shot: shotBinding(project.shots[index]), assets: $assets, selectedLayerID: $selectedLayerID, playhead: $playhead, selectedTakeID: $selectedTakeID, comparisonTakeID: $comparisonTakeID, viewerMode: $viewerMode, taskProgress: $activeTask, operationTask: $renderTask, style: $project.style, frameRate: project.frameRate, canvas: project.canvas, characters: project.characters, locations: project.locations, isRendering: isRendering, renderPreview: { render(.preview) }, renderFinal: { render(.final) }, editMask: beginMaskEditing, toggleDepth: { showsDepth.toggle() })
                } else {
                    ContentUnavailableView("샷을 선택하세요", systemImage: "film")
                }
            }
            .frame(minWidth: 330, idealWidth: 370, maxWidth: 550, maxHeight: .infinity)
        }
    }

    private var reviewWorkspace: some View {
        HSplitView {
            shotSidebar
        
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minWidth: 480, idealWidth: 760, maxWidth: .infinity, maxHeight: .infinity)
        
            if let index = selectedShotIndex {
                LayerInspector(shot: shotBinding(project.shots[index]), assets: $assets, selectedLayerID: $selectedLayerID, playhead: $playhead, selectedTakeID: $selectedTakeID, comparisonTakeID: $comparisonTakeID, viewerMode: $viewerMode, taskProgress: $activeTask, operationTask: $renderTask, style: $project.style, frameRate: project.frameRate, canvas: project.canvas, characters: project.characters, locations: project.locations, isRendering: isRendering, renderPreview: { render(.preview) }, renderFinal: { render(.final) }, reviewOnly: true)
                    .disabled(activeTask != nil)
                    .frame(minWidth: 330, idealWidth: 380, maxWidth: 500, maxHeight: .infinity)
            }
        }
    }

    private var projectWorkspace: some View {
        ProjectWorkspaceView(project: $project, assets: $assets)
    }

    private var shotSidebar: some View {
        List(selection: $selection) {
            Section("샷") {
                ForEach(project.shots) { shot in shotRow(shot) }
            }
        }
        .listStyle(.sidebar)
        .frame(minWidth: 190, idealWidth: 220, maxWidth: 280, maxHeight: .infinity)
    }

    private var projectSidebar: some View {
        List(selection: $selection) {
            Section("캐릭터") {
                ForEach(project.characters) { character in characterRow(character) }
                Button("캐릭터 추가", systemImage: "plus", action: addCharacter)
            }
            Section("장소") {
                ForEach(project.locations) { location in locationRow(location) }
                Button("장소 추가", systemImage: "plus", action: addLocation)
            }
            Section("작화") {
                Label("스타일 바이블", systemImage: "paintpalette").tag(SidebarSelection.style)
            }
        }
        .listStyle(.sidebar)
        .frame(minWidth: 210, idealWidth: 250, maxWidth: 320, maxHeight: .infinity)
    }

    private func shotRow(_ shot: Shot) -> some View {
        Label(shot.name, systemImage: "film.stack")
            .tag(SidebarSelection.shot(shot.id))
            .contextMenu {
                Button("샷 복제", systemImage: "plus.square.on.square") { duplicateShot(shot.id) }
                Button("샷 삭제", systemImage: "trash", role: .destructive) { deleteShot(shot.id) }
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

    private func beginMaskEditing() {
        guard let index = selectedShotIndex else { return }
        maskSnapshot = Dictionary(uniqueKeysWithValues: project.shots[index].layers.map { ($0.id, $0) })
        isMaskEditing = true
        viewerMode = .edit
    }

    private func shotBinding(_ original: Shot) -> Binding<Shot> {
        Binding(get: { project.shots.first(where: { $0.id == original.id }) ?? original }, set: { updated in
            guard let index = project.shots.firstIndex(where: { $0.id == original.id }) else { return }
            project.shots[index] = updated
        })
    }

    private func addShot() {
        let number = (project.shots.count + 1) * 10
        let shot = Shot(name: "SH\(String(format: "%03d", number))", frameCount: Int((project.frameRate.value * 2).rounded()))
        project.shots.append(shot)
        selection = .shot(shot.id)
    }

    private func addCharacter() {
        let character = CharacterBible(name: "새 캐릭터")
        project.characters.append(character)
        selection = .character(character.id)
    }

    private func addLocation() {
        let location = LocationBible(name: "새 장소")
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
                        ContentUnavailableView("재생할 테이크 없음", systemImage: "film", description: Text("프리뷰를 렌더한 뒤 완료된 테이크를 선택하세요."))
                    } else if viewerMode == .compare,
                              let primary = selectedTakeURL(for: project.shots[index]),
                              let secondary = takeURL(comparisonTakeID, in: project.shots[index]) {
                        HStack(spacing: 1) {
                            ResultPlayerView(url: primary, frameRate: project.frameRate, frameCount: project.shots[index].frameCount, playhead: $playhead)
                            ResultPlayerView(url: secondary, frameRate: project.frameRate, frameCount: project.shots[index].frameCount, playhead: $playhead, synchronizesPlayhead: false)
                        }
                    } else if viewerMode == .compare {
                        ContentUnavailableView("테이크 두 개를 선택하세요", systemImage: "rectangle.split.2x1", description: Text("한 테이크를 미리 본 뒤 다른 테이크에서 비교를 선택하세요."))
                    } else {
                        CanvasPreview(shot: shotBinding(project.shots[index]), frame: playhead, assets: $assets, canvas: project.canvas, selectedLayerID: selectedLayerID, tool: canvasTool, showsDepth: showsDepth, isMaskEditing: isMaskEditing)
                    }
                }
                    .navigationTitle(project.shots[index].name)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if workspace == .shot && isMaskEditing {
                            VStack(alignment: .leading, spacing: 6) {
                                Picker("마스크 도구", selection: $canvasTool) {
                                    Text("유지점").tag(CanvasTool.foreground)
                                    Text("제거점").tag(CanvasTool.background)
                                    Text("브러시 추가").tag(CanvasTool.brushAdd)
                                    Text("브러시 지우기").tag(CanvasTool.brushErase)
                                }.pickerStyle(.segmented)
                                HStack {
                                    Button("취소") {
                                        for layerIndex in project.shots[index].layers.indices {
                                            let id = project.shots[index].layers[layerIndex].id
                                            if let original = maskSnapshot[id] {
                                                project.shots[index].layers[layerIndex].mask = original.mask
                                                project.shots[index].layers[layerIndex].maskPoints = original.maskPoints
                                            }
                                        }
                                        isMaskEditing = false
                                    }
                                    Button("완료") { isMaskEditing = false }
                                    Spacer()
                                }
                            }.controlSize(.small).padding(8).background(StudioTheme.panel)
                        }
                    }
            }
        case .character(let id):
            if let index = project.characters.firstIndex(where: { $0.id == id }) {
                CharacterBibleEditor(character: $project.characters[index], assets: $assets)
            }
        case .location(let id):
            if let index = project.locations.firstIndex(where: { $0.id == id }) {
                LocationBibleEditor(location: $project.locations[index], assets: $assets)
            }
        case .style:
            StyleBibleEditor(style: $project.style, assets: $assets)
        case nil:
            ContentUnavailableView("프로젝트 항목을 선택하세요", systemImage: "sidebar.left")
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
        let media = Set(project.shots[index].takes.compactMap(\.outputRelativePath))
        project.shots.remove(at: index)
        for path in media where !project.shots.contains(where: { shot in shot.takes.contains(where: { $0.outputRelativePath == path }) }) {
            removeOwnedTakeFile(at: path)
        }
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
        renderStatus = "\(project.shots[shotIndex].name) 테이크 \(takeNumber) 렌더 중…"
        activeTask = StudioTaskProgress(title: "Rendering \(project.shots[shotIndex].name)", detail: quality == .preview ? "Creating preview Take" : "Creating final Take", startedAt: .now, expectedSeconds: quality == .preview ? 600 : 1_200)

        renderTask = Task {
            do {
                let router = RenderRouter()
                await router.register(MetalCompositorRenderer())
                await router.register(ManifestRenderer())
                let ltx = LTXVideoRuntime.resolve(developmentRoot: developmentRoot)
                if ltx.isReady { await router.register(configuredLTXRenderer(runtime: ltx)) }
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
                let identitySources = identityReferenceData(
                    layers: requestProject.shots[shotIndex].layers,
                    characters: requestProject.characters,
                    assets: request.assets
                )
                let diagnostics = isPlayableMovie(result.outputURL.path)
                    ? await analyzeTakeDiagnostics(videoURL: result.outputURL, identitySources: identitySources)
                    : TakeDiagnostics()
                if let currentShot = project.shots.firstIndex(where: { $0.id == shotID }),
                   let takeIndex = project.shots[currentShot].takes.firstIndex(where: { $0.id == take.id }) {
                    project.shots[currentShot].takes[takeIndex].rendererID = result.rendererID
                    project.shots[currentShot].takes[takeIndex].status = .completed
                    project.shots[currentShot].takes[takeIndex].outputRelativePath = result.outputURL.path
                    project.shots[currentShot].takes[takeIndex].qualityReport = diagnostics.quality
                    project.shots[currentShot].takes[takeIndex].identityReport = diagnostics.identity
                    if let finisherID = result.finisherID {
                        project.shots[currentShot].takes[takeIndex].notes += "\nFinal 마감: \(finisherName(finisherID))"
                    }
                    if !diagnostics.warnings.isEmpty {
                        project.shots[currentShot].takes[takeIndex].notes += "\nDiagnostics unavailable: \(diagnostics.warnings.joined(separator: "; "))"
                    }
                    selectedTakeID = take.id
                    if isPlayableMovie(result.outputURL.path) { viewerMode = .result }
                    renderStatus = "테이크 \(takeNumber) 완료"
                }
            } catch is CancellationError {
                if let currentShot = project.shots.firstIndex(where: { $0.id == shotID }),
                   let takeIndex = project.shots[currentShot].takes.firstIndex(where: { $0.id == take.id }) {
                    project.shots[currentShot].takes[takeIndex].status = .failed
                    project.shots[currentShot].takes[takeIndex].notes = "Cancelled"
                }
                renderStatus = "렌더 취소됨"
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
        renderStatus = "렌더 취소 중…"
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
        renderStatus = "선택한 테이크 내보내는 중…"
        activeTask = StudioTaskProgress(title: "Exporting movie", detail: "Joining promoted Takes into the final sequence", startedAt: .now, expectedSeconds: 90)
        let snapshot = project
        renderTask = Task {
            do {
                let support = try FileManager.default.url(for: .moviesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let output = support.appending(path: "\(snapshot.name)-\(UUID().uuidString.prefix(8)).mov")
                try await SequenceExporter().export(snapshot, to: output)
                renderStatus = "시퀀스 내보내기 완료"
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
            renderStatus = "자막 내보내기 완료"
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

private struct EditWorkspace: View {
    @Binding var project: RSSProject
    @Binding var selection: SidebarSelection?
    @Binding var selectedTakeID: UUID?
    let openTake: () -> Void
    @State private var hoveredShotID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("편집 시퀀스").font(.title2.weight(.semibold))
                    Text("선택한 테이크를 샷 순서대로 확인합니다.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("샷 \(project.shots.count)개 · \(totalDuration, specifier: "%.1f")초")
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
                                    Text(shot.exportablePromotedTake != nil ? "선택된 테이크" : "선택된 테이크 없음")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                .padding(10)
                                .frame(width: max(150, CGFloat(shot.frameCount) * 0.8), height: 92, alignment: .leading)
                                .background(selection == .shot(shot.id) ? StudioTheme.raisedPanel : hoveredShotID == shot.id ? StudioTheme.raisedPanel.opacity(0.8) : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(selection == .shot(shot.id) ? AnyShapeStyle(StudioTheme.prism) : AnyShapeStyle(Color.white.opacity(hoveredShotID == shot.id ? 0.12 : 0.05)), lineWidth: selection == .shot(shot.id) ? 1.5 : 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .offset(y: hoveredShotID == shot.id ? -2 : 0)
                            .shadow(color: hoveredShotID == shot.id ? StudioTheme.deepBlue.opacity(0.15) : .clear, radius: 10, y: 4)
                            .animation(.easeOut(duration: 0.14), value: hoveredShotID)
                            .onHover { hoveredShotID = $0 ? shot.id : nil }
                        }
                    }
                    Divider().frame(width: max(900, CGFloat(project.shots.reduce(0) { $0 + $1.frameCount }) * 0.8))
                    HStack(spacing: 3) {
                        ForEach(project.shots) { shot in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(shot.audioClips.isEmpty ? Color.secondary.opacity(0.12) : StudioTheme.accent.opacity(0.32))
                                .frame(width: max(150, CGFloat(shot.frameCount) * 0.8), height: 48)
                                .overlay(alignment: .leading) { Label(shot.audioClips.isEmpty ? "오디오 없음" : "오디오", systemImage: "waveform").font(.caption).padding(8) }
                        }
                    }
                }
                .padding(20)
            }
            HStack {
                Text("선택된 테이크를 확인할 샷을 고르세요.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("선택된 테이크 열기", systemImage: "play.rectangle", action: openTake)
                    .buttonStyle(PrismProminentButtonStyle())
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
    @State private var hoveredCard: String?

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 16) {
                deliverCard("출력 검사", icon: "checklist") {
                    readiness("샷 준비", ready: !project.shots.isEmpty)
                    readiness("선택된 테이크", ready: project.shots.allSatisfy { $0.exportablePromotedTake != nil })
                    readiness("오디오", ready: project.shots.contains { !$0.audioClips.isEmpty })
                    Button("프로젝트 검사", systemImage: "checkmark.seal", action: check)
                }
                deliverCard("마스터 영상", icon: "film") {
                    LabeledContent("해상도", value: "\(project.canvas.width) × \(project.canvas.height)")
                    LabeledContent("프레임 속도", value: "\(Int(project.frameRate.value)) fps")
                    LabeledContent("형식", value: "QuickTime 동영상")
                    Button("영상 내보내기", systemImage: "square.and.arrow.up", action: exportMovie)
                        .buttonStyle(PrismProminentButtonStyle())
                        .controlSize(.large)
                        .disabled(isBusy)
                }
                deliverCard("자막", icon: "captions.bubble") {
                    Text("대사 큐를 SRT 자막 파일로 내보냅니다.").foregroundStyle(.secondary)
                    LabeledContent("대사 큐", value: "\(project.shots.reduce(0) { $0 + $1.dialogueCues.count })개")
                    Button("SRT 내보내기", systemImage: "captions.bubble", action: exportSubtitles)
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
            Label(title, systemImage: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(hoveredCard == title ? AnyShapeStyle(StudioTheme.prism) : AnyShapeStyle(Color.primary))
            Divider()
            content()
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 280, alignment: .topLeading)
        .background(hoveredCard == title ? StudioTheme.raisedPanel : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(hoveredCard == title ? AnyShapeStyle(StudioTheme.prism) : AnyShapeStyle(Color(nsColor: .separatorColor)), lineWidth: hoveredCard == title ? 1.5 : 1)
        }
        .offset(y: hoveredCard == title ? -2 : 0)
        .shadow(color: hoveredCard == title ? StudioTheme.deepBlue.opacity(0.14) : .clear, radius: 12, y: 5)
        .animation(.easeOut(duration: 0.14), value: hoveredCard)
        .onHover { hoveredCard = $0 ? title : nil }
    }
}

private struct StudioTaskProgressView: View {
    let task: StudioTaskProgress

    var body: some View {
        SwiftUI.TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = max(0, context.date.timeIntervalSince(task.startedAt))
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Label(task.title, systemImage: "gearshape.2.fill")
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Text("경과 \(Self.duration(Int(elapsed)))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if let fraction = task.fraction {
                    ProgressView(value: fraction)
                } else {
                    ProgressView()
                }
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
        seconds >= 60 ? "\(Int(ceil(Double(seconds) / 60)))분" : "\(seconds)초"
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
    @Binding var operationTask: Task<Void, Never>?
    @Binding var style: StyleBible
    let frameRate: FrameRate
    let canvas: RSSCore.Canvas
    let characters: [CharacterBible]
    let locations: [LocationBible]
    let isRendering: Bool
    let renderPreview: () -> Void
    let renderFinal: () -> Void
    var editMask: () -> Void = {}
    var toggleDepth: () -> Void = {}
    var reviewOnly = false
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
    @State private var editSecondaryReferencePath: String?
    @State private var editStyleReferencePath: String?
    @State private var inspectorTab = InspectorTab.layers
    @State private var retakeStartFrame = 0
    @State private var retakeEndFrame = 47

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if reviewOnly {
                    Text(shot.name).font(.headline)
                    reviewControls
                } else {
                    shotMetadata
                    switch inspectorTab {
                    case .layers: layerControls
                    case .motion: motionControls
                    case .audio: audioControls
                    case .generate: generationControls
                    }
                }
            }.padding(10)
        }
        .controlSize(.small)
        .safeAreaInset(edge: .top, spacing: 0) {
            if !reviewOnly {
                Picker("인스펙터", selection: $inspectorTab) {
                    ForEach(InspectorTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(8)
                .background(StudioTheme.panel)
                .overlay(alignment: .bottom) { StudioTheme.prism.opacity(0.5).frame(height: 1) }
            }
        }
        .background(StudioTheme.panel)
        .alert("작업 실패", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("확인") { importError = nil }
        } message: { Text(importError ?? "") }
        .task {
            rendererChoices = RendererChoice.installed()
            synchronizeReferenceDefaults()
        }
        .onChange(of: selectedLayerID) { _, _ in synchronizeReferenceDefaults() }
        .onChange(of: editReferencePath) { _, path in
            if path != nil && path == editSecondaryReferencePath { editSecondaryReferencePath = nil }
        }
    }

    @ViewBuilder private var shotMetadata: some View {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("샷", systemImage: "film")
                        .font(.headline)
                    Spacer()
                    Text("\(canvas.width) × \(canvas.height) · \(Int(frameRate.value)) fps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    TextField("샷 이름", text: $shot.name)
                        .textFieldStyle(.roundedBorder)
                    Picker("길이", selection: Binding(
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
                Text("\(shot.frameCount) 프레임")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)

    }

    @ViewBuilder private var layerControls: some View {
            if let index = shot.layers.firstIndex(where: { $0.id == selectedLayerID }) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("레이어 이름", text: $shot.layers[index].name)
                    Picker("종류", selection: Binding(
                        get: { shot.layers[index].kind },
                        set: { kind in
                            if shot.layers[index].kind != kind {
                                shot.layers[index].bibleID = nil
                                shot.layers[index].secondaryBibleID = nil
                            }
                            shot.layers[index].kind = kind
                        }
                    )) {
                        ForEach(LayerKind.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    if shot.layers[index].kind == .character {
                        Picker("캐릭터 바이블", selection: $shot.layers[index].bibleID) {
                            Text("연결 안 됨").tag(UUID?.none)
                            ForEach(characters) { Text($0.name).tag(Optional($0.id)) }
                        }
                        if characters.count > 1 {
                            Picker("함께 있는 캐릭터", selection: $shot.layers[index].secondaryBibleID) {
                                Text("없음").tag(UUID?.none)
                                ForEach(characters.filter { $0.id != shot.layers[index].bibleID }) { Text($0.name).tag(Optional($0.id)) }
                            }
                            Text("한 이미지 안에 두 인물이 함께 있을 때만 지정하세요.")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    } else if shot.layers[index].kind == .background {
                        Picker("장소 바이블", selection: $shot.layers[index].bibleID) {
                            Text("연결 안 됨").tag(UUID?.none)
                            ForEach(locations) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                    Picker("보호", selection: $shot.layers[index].lockPolicy) {
                        ForEach(LockPolicy.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Toggle("표시", isOn: $shot.layers[index].isVisible)
                }
                .padding(12)
                .onChange(of: shot.layers[index].bibleID) { _, bibleID in
                    if bibleID == shot.layers[index].secondaryBibleID { shot.layers[index].secondaryBibleID = nil }
                    synchronizeReferenceDefaults()
                }
                .onChange(of: shot.layers[index].secondaryBibleID) { _, _ in synchronizeReferenceDefaults() }
            } else {
                ContentUnavailableView("레이어를 선택하세요", systemImage: "square.3.layers.3d", description: Text("왼쪽 사이드바에서 편집할 레이어를 선택하세요."))
            }
            if let selectedLayerID {
                LayerTransformEditor(shot: $shot, layerID: selectedLayerID, frame: playhead)
                    .id("\(selectedLayerID)-\(playhead)")
                DisclosureGroup("마스크와 깊이") {
                Button("마스크 편집", systemImage: "paintbrush", action: editMask)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130))]) {
                    Button("영역 분리", systemImage: "wand.and.stars") { segment(layerID: selectedLayerID) }
                        .disabled(isSegmenting || shot.layers.first(where: { $0.id == selectedLayerID })?.maskPoints.isEmpty != false)
                    Button("점 지우기") {
                        if let index = shot.layers.firstIndex(where: { $0.id == selectedLayerID }) { shot.layers[index].maskPoints = [] }
                    }
                    Button("깊이 생성", systemImage: "square.3.layers.3d.down.right") { generateDepth(layerID: selectedLayerID) }
                        .disabled(isProcessingDepth || shot.layers.first(where: { $0.id == selectedLayerID })?.source == nil)
                    if isSegmenting { ProgressView().controlSize(.small) }
                    if isProcessingDepth { ProgressView().controlSize(.small) }
                }
                .padding(.horizontal, 8)
                if shot.layers.first(where: { $0.id == selectedLayerID })?.depth != nil {
                    HStack {
                        Label("깊이 맵 준비됨", systemImage: "checkmark.circle.fill")
                            .font(.caption).foregroundStyle(.green)
                        Button("오버레이 보기", action: toggleDepth)
                        Button("깊이 삭제", systemImage: "trash", role: .destructive) { deleteDepth(layerID: selectedLayerID) }
                    }
                    .padding(.horizontal, 8)
                }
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
                        Label("Qwen \(recipe.model.contains("8bit") ? "8-bit" : "4-bit") · \(recipe.steps) steps · seed \(recipe.seed)", systemImage: "clock.arrow.circlepath")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Load Recipe") { loadRecipe(recipe) }
                    }
                    .padding(.horizontal, 8)
                }
                DisclosureGroup("AI 이미지 편집") {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("새 샷 이미지를 설명하세요", text: $editPrompt, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(2...5)
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                        GridRow {
                            Text("Quality").foregroundStyle(.secondary)
                            Picker("Quality", selection: $editSteps) {
                                Text("Draft · 4-bit").tag(4)
                                Text("Balanced · 4-bit").tag(12)
                                Text("Final · 8-bit").tag(30)
                            }.labelsHidden()
                        }
                        GridRow {
                            Text("Identity A").foregroundStyle(.secondary)
                            Picker("Identity Reference", selection: $editReferencePath) {
                                Text("No Reference").tag(String?.none)
                                ForEach(approvedCharacterReferences, id: \.path) { reference in
                                    Text(reference.label).tag(Optional(reference.path))
                                }
                            }.labelsHidden()
                        }
                        GridRow {
                            Text("Identity B").foregroundStyle(.secondary)
                            Picker("Second Identity Reference", selection: $editSecondaryReferencePath) {
                                Text("No Second Character").tag(String?.none)
                                ForEach(approvedCharacterReferences.filter { $0.path != editReferencePath }, id: \.path) { reference in
                                    Text(reference.label).tag(Optional(reference.path))
                                }
                            }.labelsHidden()
                        }
                        GridRow {
                            Text("Drawing Look").foregroundStyle(.secondary)
                            Picker("Drawing Look", selection: $editStyleReferencePath) {
                                Text("No Image · Use Style Bible Rules").tag(String?.none)
                                ForEach(approvedStyleReferences, id: \.path) { reference in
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
                    if editSteps >= 30 {
                        Label(highFidelityQwenReady ? "High-fidelity 8-bit model ready" : "8-bit model is not installed", systemImage: highFidelityQwenReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(highFidelityQwenReady ? .green : .orange)
                    }
                    Button("변형 이미지 생성", systemImage: "wand.and.stars") { editWithQwen(layerID: selectedLayerID) }
                        .buttonStyle(PrismProminentButtonStyle())
                        .disabled(isAIEditing || editPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || shot.layers.first(where: { $0.id == selectedLayerID })?.source == nil || (editSteps >= 30 && !highFidelityQwenReady))
                    if isAIEditing { ProgressView().controlSize(.small) }
                }
                .padding(.horizontal, 8)
                }
            }

    }

    @ViewBuilder private var motionControls: some View {
            MotionDirectionEditor(shot: $shot)
            HStack {
                Picker("생성 품질", selection: $shot.motionQuality) {
                    Text("빠르게").tag(VideoGenerationQuality.fast)
                    Text("균형").tag(VideoGenerationQuality.balanced)
                    Text("고품질").tag(VideoGenerationQuality.high)
                }
                .pickerStyle(.segmented)
                TextField("시드", value: $shot.motionSeed, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                Button("무작위 시드", systemImage: "dice") {
                    shot.motionSeed = Int.random(in: 0...Int(Int32.max))
                }
                .labelStyle(.iconOnly)
            }
            .padding(8)
            PerformanceBeatEditor(shot: $shot, playhead: $playhead, characters: characters)

            Divider()
            CameraKeyframeEditor(shot: $shot, frame: playhead)
                .id("camera-\(playhead)")
            Divider()
            InteractionEditor(shot: $shot, frame: playhead)

    }

    @ViewBuilder private var audioControls: some View {
Button("오디오 가져오기", systemImage: "waveform.badge.plus") { importAudio() }
            AudioClipEditor(shot: $shot)
            Divider()
            DialogueEditor(shot: $shot, characters: characters, frame: playhead)

    }

    @ViewBuilder private var generationControls: some View {
MotionDirectionEditor(shot: $shot)
DisclosureGroup("엔진 / 고급 설정") {
            Picker("렌더러", selection: $shot.preferredRendererID) {
                Text("자동").tag(String?.none)
                ForEach(rendererChoices) { choice in
                    Text(choice.name).tag(Optional(choice.id))
                }
            }
            .pickerStyle(.menu)
            .padding(8)
}
                GroupBox("렌더 작업") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("1. 프리뷰 생성  →  2. 움직임 검토  →  3. 최종본 생성")
                            .font(.caption).foregroundStyle(.secondary)
                        Picker("품질 검사", selection: $shot.qualityStandard) {
                            ForEach(TakeQualityStandard.allCases, id: \.self) { standard in
                                Text(standard.displayName).tag(standard)
                            }
                        }
                        Label("품질 검사는 참고용이며 검토, 최종 렌더, 선택 또는 내보내기를 막지 않습니다.", systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("최종 영상은 모션을 생성한 뒤 애니 영상 복원 모델로 선화를 다듬고 1080p 프로젝트 화면에 맞춥니다.")
                            .font(.caption).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 5) {
                            readinessRow("원본 이미지", ready: hasVisibleSource, detail: hasVisibleSource ? "준비됨" : "샷 이미지를 가져오거나 생성하세요")
                            readinessRow("움직임 지시", ready: hasMotionDirection, detail: hasMotionDirection ? "준비됨" : "모션 탭에서 움직임을 설명하세요")
                            readinessRow("영상 렌더러", ready: selectedRendererSupportsMotion, detail: selectedRendererSupportsMotion ? "모션 생성 준비됨" : "자동 또는 모션 렌더러를 선택하세요")
                            readinessRow("최종 마감", ready: true, detail: finalFinishingDescription)
                            readinessRow("인물 고정", ready: hasIdentityReference, detail: hasIdentityReference ? "승인된 레퍼런스 연결됨" : "최종 생성 전에 권장")
                            readinessRow("작화 고정", ready: resolvedStyleReference != nil, detail: resolvedStyleReference != nil ? "승인된 작화 연결됨" : "승인된 작화 레퍼런스를 추가하세요")
                        }
                        .padding(9)
                        .background(Color(nsColor: .textBackgroundColor).opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                        HStack {
                            Button("프리뷰 생성", systemImage: "play.rectangle", action: renderPreview)
                                .buttonStyle(PrismProminentButtonStyle())
                            Button("최종본 생성", systemImage: "film", action: renderFinal)
                            Spacer()
                        }
                        .disabled(isRendering || !canGenerateMotion)
                    }
                }
                .padding(8)

    }

    @ViewBuilder private var reviewControls: some View {
                        HStack {
                            Text("부분 재생성").font(.caption.weight(.semibold))
                            Stepper("From F\(retakeStartFrame + 1)", value: $retakeStartFrame, in: 0...max(shot.frameCount - 1, 0))
                                .onChange(of: retakeStartFrame) { retakeEndFrame = max(retakeEndFrame, retakeStartFrame) }
                            Stepper("To F\(min(retakeEndFrame, shot.frameCount - 1) + 1)", value: $retakeEndFrame, in: retakeStartFrame...max(shot.frameCount - 1, retakeStartFrame))
                            Button("재생 헤드 사용") {
                                retakeStartFrame = playhead
                                retakeEndFrame = min(playhead + max(Int(frameRate.value * 2) - 1, 0), shot.frameCount - 1)
                            }
                            .controlSize(.small)
                        }
                Label("렌더된 테이크", systemImage: "film.stack")
                    .font(.headline).padding(.horizontal, 8)
                if shot.takes.isEmpty {
                    ContentUnavailableView("아직 테이크가 없습니다", systemImage: "film", description: Text("프리뷰를 렌더해 첫 테이크를 만드세요."))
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
        operationTask = Task {
            defer { try? FileManager.default.removeItem(at: output) }
            do {
                let processor = try SAM21Runtime.resolve(developmentRoot: developmentRoot).processor()
                let result = try await processor.process(request)
                guard let index = shot.layers.firstIndex(where: { $0.id == layerID }) else { throw CancellationError() }
                let token = UUID().uuidString
                let maskName = "\(token)-mask.png"
                assets[maskName] = result.maskData
                let mask = AssetReference(name: "\(source.name) Mask", relativePath: "Assets/\(maskName)")
                let newLayer = Layer(name: "\(source.name) Cutout", kind: shot.layers[index].kind, source: source, lockPolicy: .layer, mask: mask, approval: .generated, bibleID: shot.layers[index].bibleID)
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
        // A newly composed scene has different geometry from the character mask.
        let mask: Data? = nil
        let dimensions = editDimensions()
        var referenceData: [Data] = []
        var identityImageNumber: Int?
        var secondaryIdentityImageNumber: Int?
        var styleImageNumber: Int?
        if let identity = editReferencePath.flatMap({ assets[URL(filePath: $0).lastPathComponent] }) {
            referenceData.append(identity)
            identityImageNumber = referenceData.count + 1
        }
        if editSecondaryReferencePath != editReferencePath,
           let secondary = editSecondaryReferencePath.flatMap({ assets[URL(filePath: $0).lastPathComponent] }) {
            referenceData.append(secondary)
            secondaryIdentityImageNumber = referenceData.count + 1
        }
        if let styleReference = resolvedStyleReference,
           styleReference.relativePath != editReferencePath,
           styleReference.relativePath != editSecondaryReferencePath,
           let data = assets[URL(filePath: styleReference.relativePath).lastPathComponent] {
            referenceData.append(data)
            styleImageNumber = referenceData.count + 1
        }
        let selectedCharacter = editReferencePath.flatMap { path in
            characters.first { character in character.approvedReferences.contains { $0.relativePath == path } }
        }
        let selectedSecondaryCharacter = editSecondaryReferencePath.flatMap { path in
            characters.first { character in character.approvedReferences.contains { $0.relativePath == path } }
        }
        let prompt = ImageEditPromptCompiler().compile(
            direction: editPrompt,
            canvas: canvas,
            layerKind: originalLayer.kind,
            character: selectedCharacter,
            secondaryCharacter: selectedSecondaryCharacter,
            style: style,
            references: .init(identityImageNumber: identityImageNumber, secondaryIdentityImageNumber: secondaryIdentityImageNumber, styleImageNumber: styleImageNumber)
        )
        let taskStart = Date.now
        let recipePrompt = editPrompt
        let recipeSteps = editSteps
        let recipeSeed = editSeed
        let modelID = editSteps >= 30 ? QwenImageEditRuntime.highFidelityModel : QwenImageEditRuntime.model
        let runtime = QwenImageEditRuntime.resolve(model: modelID, developmentRoot: developmentRoot)
        let recipeReference = editReferencePath.flatMap { path in approvedCharacterReferences.first { $0.path == path }?.asset }
        let recipeSecondaryReference = editSecondaryReferencePath.flatMap { path in approvedCharacterReferences.first { $0.path == path }?.asset }
        let recipeStyleReference = resolvedStyleReference
        let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let request = ImageEditRequest(sourceData: sourceData, referenceData: referenceData, maskData: mask, prompt: prompt, negativePrompt: ImageEditPromptCompiler.negativePrompt, width: dimensions.width, height: dimensions.height, steps: editSteps, seed: editSeed, outputDirectory: output) { progress in
            Task { @MainActor in
                taskProgress = StudioTaskProgress(title: "Generating shot image", detail: progress.stage, startedAt: taskStart, expectedSeconds: editSteps <= 4 ? 240 : editSteps <= 12 ? 600 : 1_300, fraction: progress.fraction)
            }
        }
        isAIEditing = true
        taskProgress = StudioTaskProgress(title: "Generating shot image", detail: "Qwen is composing the scene at the Shot aspect ratio", startedAt: .now, expectedSeconds: editSteps <= 4 ? 240 : editSteps <= 12 ? 600 : 1_300)
        operationTask = Task {
            defer { try? FileManager.default.removeItem(at: output) }
            do {
                let result = try await runtime.processor().edit(request)
                let name = "\(UUID().uuidString)-qwen-edit.png"
                assets[name] = result.imageData
                let edited = AssetReference(name: "\(source.name) AI Edit", relativePath: "Assets/\(name)")
                var recipe = ImageEditRecipe(processorID: result.processorID, model: modelID, prompt: recipePrompt, steps: recipeSteps, guidance: 4, seed: recipeSeed, reference: recipeReference)
                recipe.secondaryReference = recipeSecondaryReference
                recipe.source = source
                recipe.styleReference = recipeStyleReference
                recipe.composedPrompt = request.prompt
                recipe.width = request.width
                recipe.height = request.height
                let layer = Layer(name: "\(originalLayer.name) AI Edit", kind: originalLayer.kind, source: edited, lockPolicy: .identity, approval: .generated, imageEditRecipe: recipe, bibleID: selectedCharacter?.id ?? originalLayer.bibleID, secondaryBibleID: selectedSecondaryCharacter?.id)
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

    private var approvedStyleReferences: [(path: String, label: String, asset: AssetReference)] {
        style.approvedProductionReferences.map { ($0.relativePath, $0.name, $0) }
    }

    private var resolvedStyleReference: AssetReference? {
        if let path = editStyleReferencePath,
           let selected = approvedStyleReferences.first(where: { $0.path == path })?.asset { return selected }
        return nil
    }

    private var hasVisibleSource: Bool {
        shot.layers.contains { $0.isVisible && $0.source != nil }
    }

    private var highFidelityQwenReady: Bool {
        QwenImageEditRuntime.resolve(model: QwenImageEditRuntime.highFidelityModel, developmentRoot: developmentRoot).isReady
    }

    private var hasMotionDirection: Bool {
        !shot.motionPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var finalFinishingDescription: String {
        RealESRGANMLXRuntime.resolve(developmentRoot: developmentRoot).isReady
            ? "MLX 애니 영상 복원"
            : "기본 1080p 마감"
    }

    private var hasVideoRenderer: Bool {
        rendererChoices.contains(where: \.supportsMotion)
    }

    private var selectedRendererSupportsMotion: Bool {
        guard let id = shot.preferredRendererID else { return hasVideoRenderer }
        return rendererChoices.first(where: { $0.id == id })?.supportsMotion == true
    }

    private var hasIdentityReference: Bool {
        !characters.flatMap(\.approvedReferences).isEmpty
    }

    private var canGenerateMotion: Bool {
        hasVisibleSource && hasMotionDirection && selectedRendererSupportsMotion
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
        editSecondaryReferencePath = recipe.secondaryReference?.relativePath
        editStyleReferencePath = recipe.styleReference?.relativePath
    }

    private func synchronizeReferenceDefaults() {
        guard let layer = shot.layers.first(where: { $0.id == selectedLayerID }) else {
            editReferencePath = nil
            editSecondaryReferencePath = nil
            editStyleReferencePath = nil
            return
        }
        if layer.kind == .character,
           let bibleID = layer.bibleID,
           let character = characters.first(where: { $0.id == bibleID }) {
            editReferencePath = character.approvedReferences.first?.relativePath
            let secondaryID = layer.secondaryBibleID
                ?? shot.layers.first(where: { $0.isVisible && $0.kind == .character && $0.bibleID != nil && $0.bibleID != bibleID })?.bibleID
            editSecondaryReferencePath = secondaryID
                .flatMap { id in characters.first(where: { $0.id == id }) }
                .flatMap { $0.approvedReferences.first?.relativePath }
        } else {
            editReferencePath = nil
            editSecondaryReferencePath = nil
        }
        editStyleReferencePath = nil
    }

    private func duplicateLayer(_ id: UUID) {
        selectedLayerID = shot.duplicateLayer(id)
    }

    private func deleteLayer(_ id: UUID) {
        shot.removeLayer(id)
        if selectedLayerID == id { selectedLayerID = nil }
    }

    private func approve(layerID: UUID) {
        guard let index = shot.layers.firstIndex(where: { $0.id == layerID }) else { return }
        shot.layers[index].approval = .approved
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
        operationTask = Task {
            defer { try? FileManager.default.removeItem(at: output) }
            do {
                let result = try await DepthAnythingRuntime.resolve(developmentRoot: developmentRoot).processor().processDepth(request)
                guard let index = shot.layers.firstIndex(where: { $0.id == layerID }) else { throw CancellationError() }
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
        let outputPath = shot.takes[index].outputRelativePath
        if selectedTakeID == shot.takes[index].id {
            selectedTakeID = nil
            viewerMode = .edit
        }
        if comparisonTakeID == shot.takes[index].id {
            comparisonTakeID = nil
            viewerMode = .result
        }
        shot.takes.remove(at: index)
        if let outputPath, !shot.takes.contains(where: { $0.outputRelativePath == outputPath }) {
            removeOwnedTakeFile(at: outputPath)
        }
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
        operationTask = Task {
            do {
                let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let output = support.appending(path: "RSS Studio/Renders/\(plan.projectID)/\(plan.shotID)", directoryHint: .isDirectory)
                let router = RenderRouter()
                await router.register(MetalCompositorRenderer())
                await router.register(ManifestRenderer())
                let ltx = LTXVideoRuntime.resolve(developmentRoot: developmentRoot)
                if ltx.isReady { await router.register(configuredLTXRenderer(runtime: ltx)) }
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
                let identitySources = identityReferenceData(
                    layers: plan.layers.map(\.layer),
                    characters: plan.characters,
                    assets: request.assets
                )
                let diagnostics = isPlayableMovie(result.outputURL.path)
                    ? await analyzeTakeDiagnostics(videoURL: result.outputURL, identitySources: identitySources)
                    : TakeDiagnostics()
                if let resultIndex = shot.takes.firstIndex(where: { $0.id == take.id }) {
                    shot.takes[resultIndex].rendererID = result.rendererID
                    shot.takes[resultIndex].status = .completed
                    shot.takes[resultIndex].outputRelativePath = result.outputURL.path
                    shot.takes[resultIndex].qualityReport = diagnostics.quality
                    shot.takes[resultIndex].identityReport = diagnostics.identity
                    if let finisherID = result.finisherID {
                        shot.takes[resultIndex].notes += "\nFinal 마감: \(finisherName(finisherID))"
                    }
                    if !diagnostics.warnings.isEmpty {
                        shot.takes[resultIndex].notes += "\nDiagnostics unavailable: \(diagnostics.warnings.joined(separator: "; "))"
                    }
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
        shot.removeLayer(shot.layers[index].id)
        selectedLayerID = nil
    }

    private func analyzeTake(at index: Int) {
        guard shot.takes.indices.contains(index), let path = shot.takes[index].outputRelativePath, isPlayableMovie(path) else { return }
        let takeID = shot.takes[index].id
        taskProgress = StudioTaskProgress(title: "Checking Take quality", detail: "Measuring motion and frame stability", startedAt: .now, expectedSeconds: 15)
        operationTask = Task {
            do {
                let identitySources = identityReferenceData(layers: shot.layers, characters: characters, assets: assets)
                let diagnostics = await analyzeTakeDiagnostics(videoURL: URL(filePath: path), identitySources: identitySources)
                if let current = shot.takes.firstIndex(where: { $0.id == takeID }) {
                    shot.takes[current].qualityReport = diagnostics.quality
                    shot.takes[current].identityReport = diagnostics.identity
                    if !diagnostics.warnings.isEmpty {
                        shot.takes[current].notes += "\nDiagnostics unavailable: \(diagnostics.warnings.joined(separator: "; "))"
                    }
                }
                if !diagnostics.warnings.isEmpty { importError = diagnostics.warnings.joined(separator: "\n") }
            }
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
        operationTask = Task {
            do {
                let patcher = VideoRangePatcher()
                let startFrame = try await patcher.framePNG(from: URL(filePath: originalPath), atFrame: range.start, frameRate: frameRate)
                let endFrame = try await patcher.framePNG(from: URL(filePath: originalPath), atFrame: range.end, frameRate: frameRate)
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
                // The extracted frame already contains every layer and camera transform.
                segmentPlan.layers = Array(segmentPlan.layers.filter { $0.source != nil }.prefix(1))
                segmentPlan.layers[0].mask = nil
                segmentPlan.layers[0].depth = nil
                segmentPlan.layers[0].opacity = 1
                segmentPlan.layers[0].lockPolicy = .identity
                segmentPlan.tracks = []

                let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let output = support.appending(path: "RSS Studio/Renders/\(fullPlan.projectID)/\(fullPlan.shotID)", directoryHint: .isDirectory)
                let router = RenderRouter()
                let ltx = LTXVideoRuntime.resolve(developmentRoot: developmentRoot)
                if ltx.isReady { await router.register(LTXVideoRenderer(runtime: ltx)) }
                var request = RenderRequest(plan: segmentPlan, rendererID: parent.rendererID == "local.ltx-2.5-mlx" ? parent.rendererID : nil, outputDirectory: output, assets: segmentAssets)
                request.endingFrameData = endFrame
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
                let identitySources = identityReferenceData(
                    layers: fullPlan.layers.map(\.layer),
                    characters: fullPlan.characters,
                    assets: assets
                )
                let diagnostics = await analyzeTakeDiagnostics(videoURL: patchedURL, identitySources: identitySources)
                var continuity: PatchContinuityReport?
                var continuityWarning: String?
                do {
                    continuity = try await patcher.continuity(in: patchedURL, around: range, frameRate: frameRate, totalFrames: shot.frameCount)
                } catch {
                    continuityWarning = error.localizedDescription
                }
                if let current = shot.takes.firstIndex(where: { $0.id == take.id }) {
                    shot.takes[current].status = .completed
                    shot.takes[current].outputRelativePath = patchedURL.path
                    shot.takes[current].qualityReport = diagnostics.quality
                    shot.takes[current].patchContinuity = continuity
                    shot.takes[current].identityReport = diagnostics.identity
                    let warnings = diagnostics.warnings + [continuityWarning].compactMap { $0 }
                    if !warnings.isEmpty {
                        shot.takes[current].notes += "\nDiagnostics unavailable: \(warnings.joined(separator: "; "))"
                    }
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
    let characters: [CharacterBible]
    @State private var kind = PerformanceBeatKind.gesture
    @State private var instruction = ""
    @State private var characterBibleID: UUID?

    private var availableCharacters: [CharacterBible] {
        let ids = Set(shot.layers.filter { $0.isVisible && $0.kind == .character }
            .flatMap { [$0.bibleID, $0.secondaryBibleID].compactMap { $0 } })
        return characters.filter { ids.contains($0.id) }
    }

    var body: some View {
        GroupBox("연기 타이밍") {
            VStack(alignment: .leading, spacing: 10) {
                Text("현재 프레임에 표정과 동작을 배치합니다. 대상 캐릭터를 고르면 다른 인물에게 동작이 섞이지 않도록 영상 지시에 반영합니다.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(shot.performanceBeats.sorted { $0.frame < $1.frame }) { beat in
                    HStack {
                        Text("F\(beat.frame)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            if let id = beat.characterBibleID,
                               let character = characters.first(where: { $0.id == id }) {
                                Text(character.name).font(.caption2.weight(.semibold)).foregroundStyle(.tint)
                            }
                            Label(beat.instruction, systemImage: icon(for: beat.kind)).lineLimit(2)
                        }
                        Spacer()
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            shot.performanceBeats.removeAll { $0.id == beat.id }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    Picker("대상", selection: $characterBibleID) {
                        Text("장면 전체").tag(UUID?.none)
                        ForEach(availableCharacters) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .frame(width: 120)
                    Picker("동작", selection: $kind) {
                        Text("눈 깜빡임").tag(PerformanceBeatKind.blink)
                        Text("표정").tag(PerformanceBeatKind.expression)
                        Text("시선").tag(PerformanceBeatKind.gaze)
                        Text("제스처").tag(PerformanceBeatKind.gesture)
                        Text("머리카락 / 옷").tag(PerformanceBeatKind.secondaryMotion)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    TextField("F\(playhead + 1)에서 어떤 동작을 하나요?", text: $instruction)
                    Button("추가", systemImage: "plus", action: add)
                        .disabled(instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                HStack {
                    Button("자연스럽게 눈 깜빡임") { addQuick(.blink, "closes and reopens both eyes naturally once") }
                    Button("작게 손 흔들기") { addQuick(.gesture, "raises one hand and gives a small restrained wave") }
                    Button("잠깐 옆 보기") { addQuick(.gaze, "briefly shifts the eyes to the side, then returns") }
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
        shot.performanceBeats.append(PerformanceBeat(frame: playhead, kind: kind, instruction: instruction, characterBibleID: characterBibleID))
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
                        Stepper("Start F\(clip.startFrame + 1)", value: Binding(get: { clip.startFrame }, set: { shot.moveAudioClip(clip.id, to: $0) }), in: 0...max(shot.frameCount - 1, 0))
                        Stepper("\(clip.frameCount)f", value: $clip.frameCount, in: 1...max(shot.frameCount - clip.startFrame, 1))
                        Slider(value: $clip.gain, in: 0...2).frame(width: 80)
                        Text("\(clip.gain, format: .number.precision(.fractionLength(1)))×").monospacedDigit().frame(width: 32)
                        Button("Delete", systemImage: "trash", role: .destructive) { shot.removeAudioClip(clip.id) }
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
        GroupBox("접촉 가이드") {
            VStack(alignment: .leading, spacing: 6) {
                Text("손과 소품처럼 닿아 있어야 할 두 지점을 지정합니다. 현재 영상 모델에는 시간대별 접촉 지시로 전달됩니다.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Picker("주체", selection: $subjectID) {
                        Text("주체").tag(UUID?.none)
                        ForEach(shot.layers) { Text($0.name).tag(Optional($0.id)) }
                    }
                    TextField("접촉 지점", text: $subjectAnchor).textFieldStyle(.roundedBorder)
                    Picker("대상", selection: $objectID) {
                        Text("대상").tag(UUID?.none)
                        ForEach(shot.layers) { Text($0.name).tag(Optional($0.id)) }
                    }
                    TextField("접촉 지점", text: $objectAnchor).textFieldStyle(.roundedBorder)
                    Button("접촉 추가", systemImage: "link") { addConstraint() }
                        .disabled(subjectID == nil || objectID == nil || subjectID == objectID)
                }
                ForEach(shot.constraints) { constraint in
                    HStack {
                        Text(description(for: constraint)).font(.caption)
                        Spacer()
                        Toggle("유지", isOn: binding(for: constraint.id)).labelsHidden()
                        Button("삭제", systemImage: "xmark.circle") { shot.constraints.removeAll { $0.id == constraint.id } }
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
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: isSelected ? "play.circle.fill" : take.isPromoted ? "star.fill" : statusIcon)
                    .font(.title3)
                    .foregroundStyle(isSelected ? AnyShapeStyle(StudioTheme.prism) : take.isPromoted ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(Color.secondary))
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("테이크 \(take.number)").font(.headline)
                        if take.isPromoted {
                            Text("선택됨").font(.caption2.bold()).foregroundStyle(StudioTheme.ice)
                        }
                    }
                    Text("\(rendererName) · \(takeStatusName)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if take.status == .completed, let path = take.outputRelativePath {
                    if isPlayableMovie(path) {
                        Button("검토", systemImage: "play.fill") { preview() }
                            .buttonStyle(PrismProminentButtonStyle())
                    } else {
                        Button("열기", systemImage: "doc") { NSWorkspace.shared.open(URL(filePath: path)) }
                    }
                }
                if take.status == .failed {
                    Button("재시도", systemImage: "arrow.clockwise") { retry() }
                        .disabled(take.renderPlan == nil || isRetaking)
                }
                Menu {
                    if take.status == .completed, let path = take.outputRelativePath {
                        if isPlayableMovie(path) {
                            Button("현재 테이크와 비교", systemImage: "rectangle.split.2x1", action: compare)
                                .disabled(isSelected)
                        }
                        Button("Finder에서 보기", systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)]) }
                        Button("테이크 선택", systemImage: "star", action: promote)
                            .disabled(take.isPromoted)
                        Button("변형 생성", systemImage: "arrow.clockwise", action: retake)
                            .disabled(take.renderPlan == nil || isRetaking)
                        Button("선택 구간 재생성", systemImage: "timeline.selection", action: patch)
                            .disabled(take.renderPlan == nil || isRetaking)
                        Button("움직임 분석", systemImage: "waveform.path.ecg", action: analyze)
                    }
                    Divider()
                    Button("테이크 삭제", systemImage: "trash", role: .destructive, action: delete)
                        .disabled(take.status == .rendering)
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .help("테이크 작업 더 보기")
            }
            TextField("테이크 메모", text: $take.notes)
                .textFieldStyle(.roundedBorder)
            if take.status == .completed {
                Button(take.isPromoted ? "선택된 테이크" : "테이크 선택", systemImage: "star", action: promote)
                    .disabled(take.isPromoted)
            }
            if let plan = take.renderPlan {
                Text("\(plan.quality == .preview ? "프리뷰" : "최종") · \(motionQualityName(plan.motionQuality ?? .balanced)) · 시드 \(plan.motionSeed ?? 0) · \(plan.frameCount)프레임 · 레이어 \(plan.layers.count)개")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if take.rendererID == "local.metal-compositor",
               take.renderPlan?.motionPrompt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
                Label("정적 레이어 프리뷰 — 움직임이 생성되지 않았습니다", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(.orange)
            } else if take.rendererID == "local.ltx-2.5-mlx", take.status == .completed {
                Label("움직임 생성 테이크", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(.green)
            }
            if let report = take.qualityReport {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        qualityLabel(report.hasVisibleMotion(for: qualityStandard), good: "움직임 감지", bad: "대부분 정지", goodIcon: "figure.walk.motion", badIcon: "pause.circle.fill")
                        qualityLabel(!report.hasFlickerRisk(for: qualityStandard), good: "밝기 안정", bad: "깜빡임 위험", goodIcon: "sun.max.fill", badIcon: "bolt.trianglebadge.exclamationmark.fill")
                    }
                    HStack(spacing: 12) {
                        if allowsCompositionChange {
                            Label("연출된 카메라", systemImage: "camera.fill").foregroundStyle(.secondary)
                        } else {
                            qualityLabel(!report.hasCompositionDrift(for: qualityStandard), good: "구도 안정", bad: "구도 흔들림", goodIcon: "viewfinder", badIcon: "rectangle.badge.exclamationmark")
                        }
                        qualityLabel(!report.hasSubjectDrift(for: qualityStandard), good: "인물 안정", bad: "인물 흔들림", goodIcon: "person.crop.rectangle", badIcon: "person.crop.rectangle.badge.exclamationmark")
                        Spacer()
                        Text("정지 \(Int((report.stillFrameRatio * 100).rounded()))%").foregroundStyle(.secondary)
                    }
                }
                .font(.caption.weight(.medium))
                if (!report.passes(qualityStandard, allowsCompositionChange: allowsCompositionChange) || take.identityReport?.suggestsReview == true), take.renderPlan != nil {
                    Button("보정해 새 테이크 생성", systemImage: "wand.and.stars", action: improve)
                        .buttonStyle(PrismProminentButtonStyle())
                        .disabled(isRetaking)
                }
                if let count = report.issueFrames?.count, count > 0 {
                    Label("타임라인 문제 표시 \(count)개", systemImage: "exclamationmark.diamond.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            if take.parentTakeID != nil {
                Label("이전 테이크에서 파생됨", systemImage: "arrow.triangle.branch")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let range = take.patchedRange {
                Label("F\(range.start + 1)–F\(range.end + 1) 교체됨", systemImage: "timeline.selection")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let continuity = take.patchContinuity {
                Label(continuity.hasVisibleSeam ? "편집 경계가 튈 수 있음" : "편집 경계 안정", systemImage: continuity.hasVisibleSeam ? "waveform.path.badge.exclamationmark" : "checkmark.seal.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(continuity.hasVisibleSeam ? .orange : .green)
            }
            if let identity = take.identityReport {
                Label(identityLabel(identity), systemImage: identity.suggestsReview ? "person.crop.circle.badge.exclamationmark" : "person.crop.circle.badge.checkmark")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(identity.suggestsReview ? .orange : .secondary)
            }
        }
        .padding(12)
        .background(isSelected ? StudioTheme.raisedPanel : isHovering ? StudioTheme.raisedPanel.opacity(0.8) : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? AnyShapeStyle(StudioTheme.prism) : AnyShapeStyle(Color.white.opacity(isHovering ? 0.12 : 0.05)), lineWidth: isSelected ? 1.5 : 1)
        }
        .offset(y: isHovering ? -1 : 0)
        .shadow(color: isHovering ? StudioTheme.deepBlue.opacity(0.13) : .clear, radius: 10, y: 4)
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .onHover { isHovering = $0 }
    }

    private var rendererName: String {
        switch take.rendererID {
        case "local.ltx-2.5-mlx": "LTX 2.5"
        case "local.metal-compositor": "레이어 프리뷰"
        case "local.manifest": "렌더 계획"
        case "automatic", "pending": "자동"
        default: take.rendererID
        }
    }

    private func identityLabel(_ report: VisualIdentityReport) -> String {
        if let reason = report.reviewReason { return reason }
        if let detected = report.faceDetectedFrames, report.usedFaceFocus == true {
            let references = report.referenceCount.map { " · 레퍼런스 \($0)장" } ?? ""
            return "얼굴 일관성 양호 · \(detected)/\(report.sampledFrames) 프레임 감지\(references)"
        }
        return "인물 일관성 변화량 \(String(format: "%.2f", report.maximumTemporalDistance))"
    }

    private var takeStatusName: String {
        switch take.status {
        case .queued: "대기 중"
        case .rendering: "렌더 중"
        case .completed: "완료"
        case .failed: "실패"
        }
    }

    private func motionQualityName(_ quality: VideoGenerationQuality) -> String {
        switch quality {
        case .fast: "빠르게"
        case .balanced: "균형"
        case .high: "고품질"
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
                .id(url)
                .background(Color.black)
            HStack {
                Text(url.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("Finder에서 보기", systemImage: "folder") {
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
                guard time.seconds.isFinite else { return }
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
        guard let player = view.player, player.currentTime().seconds.isFinite else { return }
        if !synchronizesPlayhead { player.pause() }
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

private func removeOwnedTakeFile(at path: String) {
    let file = URL(filePath: path).standardizedFileURL
    let temporaryRoot = FileManager.default.temporaryDirectory.standardizedFileURL
    let supportRoot = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "RSS Studio/Renders", directoryHint: .isDirectory).standardizedFileURL
    func isInside(_ url: URL, root: URL) -> Bool {
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return url.path.hasPrefix(rootPath)
    }
    guard isInside(file, root: temporaryRoot) || isInside(file, root: supportRoot) else { return }
    let parent = file.deletingLastPathComponent()
    if file.lastPathComponent == "take.mov", isInside(parent, root: supportRoot) {
        try? FileManager.default.removeItem(at: parent)
    } else {
        try? FileManager.default.removeItem(at: file)
    }
}

private struct TakeDiagnostics {
    var quality: VideoQualityReport?
    var identity: VisualIdentityReport?
    var warnings: [String] = []
}

private func identityReferenceData(layers: [Layer], characters: [CharacterBible], assets: [String: Data]) -> [Data] {
    let characterLayers = layers.filter { $0.isVisible && $0.kind == .character }
    for layer in characterLayers {
        if let bibleID = layer.bibleID,
           let bible = characters.first(where: { $0.id == bibleID }) {
            let references = bible.approvedReferences.prefix(6).compactMap {
                assets[URL(filePath: $0.relativePath).lastPathComponent]
            }
            if !references.isEmpty { return references }
        }
        if let source = layer.source,
           let data = assets[URL(filePath: source.relativePath).lastPathComponent] { return [data] }
    }
    return []
}

private func analyzeTakeDiagnostics(videoURL: URL, identitySources: [Data]) async -> TakeDiagnostics {
    var result = TakeDiagnostics()
    do {
        result.quality = try await VideoQualityAnalyzer().analyze(videoURL)
    } catch {
        result.warnings.append("Motion/stability check failed: \(error.localizedDescription)")
    }
    if !identitySources.isEmpty {
        do {
            result.identity = try await VisualIdentityAnalyzer().analyze(referenceData: identitySources, videoURL: videoURL)
        } catch {
            result.warnings.append("Identity check failed: \(error.localizedDescription)")
        }
    }
    return result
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
        GroupBox("카메라 • F\(frame + 1)") {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                    cameraField("가로 이동", $x)
                    cameraField("세로 이동", $y)
                    cameraField("확대", $zoom)
                    cameraField("회전", $rotation)
                }
                HStack {
                    interpolationPicker
                    Button("카메라 키프레임 설정", systemImage: "camera.aperture") { setKeyframe() }
                    Button("삭제", systemImage: "trash", role: .destructive) { deleteKeyframe() }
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
        Picker("보간", selection: $interpolation) {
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
    let supportsMotion: Bool

    static let metal = RendererChoice(id: "local.metal-compositor", name: "Metal Layer Compositor · Still/Keyframes", supportsMotion: false)
    static let manifest = RendererChoice(id: "local.manifest", name: "Manifest Only", supportsMotion: false)
    static let ltx = RendererChoice(id: "local.ltx-2.5-mlx", name: "LTX 2.5 MLX", supportsMotion: true)

    static func installed() -> [RendererChoice] {
        var choices = [metal, manifest]
        if LTXVideoRuntime.resolve(developmentRoot: developmentRoot).isReady { choices.append(ltx) }
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return choices }
        let directory = support.appending(path: "RSS Studio/Renderers", directoryHint: .isDirectory)
        if let plugins = try? RendererPluginManifest.load(from: directory) {
            choices += plugins.map { RendererChoice(id: $0.manifest.id, name: $0.manifest.displayName, supportsMotion: $0.manifest.capabilities.contains(.videoGeneration)) }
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
        GroupBox("변형 • F\(frame + 1)") {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                    numberField("X", $x)
                    numberField("Y", $y)
                    numberField("크기", $scale)
                    numberField("회전", $rotation)
                    numberField("불투명도", $opacity)
                }
                HStack {
                    Picker("보간", selection: $interpolation) {
                        ForEach(Interpolation.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Button("키프레임 설정", systemImage: "diamond.fill") { setKeyframe() }
                    Button("삭제", systemImage: "trash", role: .destructive) { deleteKeyframe() }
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

extension Interpolation {
    var label: String {
        switch self { case .hold: "유지"; case .linear: "선형"; case .easeInOut: "부드럽게" }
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
    let isMaskEditing: Bool

    var body: some View {
        GeometryReader { geometry in
            let size = fittedSize(in: geometry.size)
            let pixelScale = size.width / Double(canvas.width)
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
                            .rotationEffect(.degrees(-(values["rotation"] ?? 0)))
                            .offset(x: (values["x"] ?? 0) * pixelScale, y: -(values["y"] ?? 0) * pixelScale)
                            .opacity(layer.opacity * (values["opacity"] ?? 1))
                            .scaleEffect(cameraValues["zoom"] ?? 1)
                            .rotationEffect(.degrees(-(cameraValues["rotation"] ?? 0)))
                            .offset(x: -(cameraValues["x"] ?? 0) * pixelScale, y: (cameraValues["y"] ?? 0) * pixelScale)
                    }
                }
                if let layer = shot.layers.first(where: { $0.id == selectedLayerID }) {
                    let imageRect = selectedImageRect(in: size) ?? CGRect(origin: .zero, size: size)
                    ForEach(layer.maskPoints) { point in
                        Circle().fill(point.label == .foreground ? .green : .red)
                            .frame(width: 12, height: 12)
                            .position(CGPoint(x: imageRect.minX + point.x * imageRect.width, y: imageRect.minY + point.y * imageRect.height).applying(displayTransform(in: size)))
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
                            .rotationEffect(.degrees(-(cameraValues["rotation"] ?? 0)))
                            .offset(x: -(cameraValues["x"] ?? 0) * pixelScale, y: (cameraValues["y"] ?? 0) * pixelScale)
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
            .clipped()
            .shadow(radius: 12)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { drag in
                guard isMaskEditing else { return }
                guard let index = shot.layers.firstIndex(where: { $0.id == selectedLayerID }) else { return }
                let originX = (geometry.size.width - size.width) / 2
                let originY = (geometry.size.height - size.height) / 2
                let imageRect = selectedImageRect(in: size) ?? CGRect(origin: .zero, size: size)
                let normalize: (CGPoint) -> MaskPoint? = { location in
                    let transform = displayTransform(in: size)
                    guard abs(transform.a * transform.d - transform.b * transform.c) > 0.000001 else { return nil }
                    let local = CGPoint(x: location.x - originX, y: location.y - originY).applying(transform.inverted())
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
                    if let edited = try? MaskRasterEditor().applying(points: [start, end], radius: 0.02, mode: tool == .brushAdd ? .add : .erase, to: data) {
                        let name = "\(UUID())-mask.png"
                        assets[name] = edited
                        shot.layers[index].mask = AssetReference(name: mask.name, relativePath: "Assets/\(name)")
                    }
                }
            })
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func displayTransform(in size: CGSize) -> CGAffineTransform {
        let values = selectedLayerID.map { trackValues(for: $0) } ?? [:]
        let pixels = size.width / Double(canvas.width)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let scale = values["scale"] ?? 1
        let zoom = max(cameraValues["zoom"] ?? 1, 0.01)
        return CGAffineTransform(translationX: -center.x, y: -center.y)
            .concatenating(CGAffineTransform(rotationAngle: -(values["rotation"] ?? 0) * .pi / 180).scaledBy(x: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: (values["x"] ?? 0) * pixels, y: -(values["y"] ?? 0) * pixels))
            .concatenating(CGAffineTransform(rotationAngle: -(cameraValues["rotation"] ?? 0) * .pi / 180).scaledBy(x: zoom, y: zoom))
            .concatenating(CGAffineTransform(translationX: center.x - (cameraValues["x"] ?? 0) * pixels, y: center.y + (cameraValues["y"] ?? 0) * pixels))
    }

    private func fittedSize(in available: CGSize) -> CGSize {
        let width = max(1, available.width)
        let height = max(1, available.height)
        let scale = max(0.001, min(width / Double(canvas.width), height / Double(canvas.height)))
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
                if let mask { Image(nsImage: mask).resizable().scaledToFit().luminanceToAlpha() } else { Rectangle() }
            }
    }
}

struct ExposureEditor: View {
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
                                if visemeFrames.contains(frame) { Circle().fill(StudioTheme.ice).frame(width: 5, height: 5) }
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
                    ForEach(1...4, id: \.self) { Text("\($0) Frames").tag($0) }
                }
                .pickerStyle(.menu)
                .frame(width: 110)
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
