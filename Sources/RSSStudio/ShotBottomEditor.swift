import RSSCore
import SwiftUI

struct ShotBottomEditor: View {
    enum Mode: String, CaseIterable { case timeline = "Timeline", xSheet = "X-Sheet", curves = "Curves" }
    @Binding var shot: Shot
    let selectedLayerID: UUID?
    @Binding var playhead: Int
    let issueFrames: [Int]
    @State private var mode = Mode.timeline
    @State private var zoom: Double = 1
    @State private var availableWidth: CGFloat = 600
    private var pixelsPerFrame: CGFloat { max(1, (availableWidth - 144) / CGFloat(max(1, shot.frameCount))) * zoom }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Bottom Editor", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 230)
                Spacer()
                if mode == .timeline {
                    Button("Fit") { zoom = 1 }.help("Fit the entire shot in the timeline")
                    Slider(value: $zoom, in: 1...8).frame(width: 70).accessibilityLabel("Timeline Zoom")
                }
            }.font(.caption).padding(8)
            HStack {
                Button("First Frame", systemImage: "backward.end") { playhead = 0 }.labelStyle(.iconOnly).help("First Frame")
                Slider(value: Binding(get: { Double(playhead) }, set: { playhead = Int($0.rounded()) }), in: 0...Double(max(1, shot.frameCount - 1)), step: 1).accessibilityLabel("Playhead")
                Text("F\(playhead + 1) / \(shot.frameCount)").monospacedDigit().fixedSize()
            }.font(.caption).padding(.horizontal, 8).padding(.bottom, 6)
            Divider()
            switch mode {
            case .timeline: timeline
            case .xSheet: ExposureEditor(shot: $shot, selectedLayerID: selectedLayerID, playhead: $playhead, issueFrames: issueFrames)
            case .curves: TrackCurveEditor(shot: $shot, playhead: $playhead)
            }
        }.background(StudioTheme.panel)
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { availableWidth = max(0, proxy.size.width) }
                .onChange(of: proxy.size.width) { availableWidth = max(0, proxy.size.width) }
        })
    }

    private var timeline: some View {
        ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: 2) {
                trackRow("Camera", markers: shot.tracks.filter { $0.target == .camera }.flatMap(\.keyframes).map(\.frame))
                ForEach(shot.layers) { layer in
                    trackRow(layer.name, markers: shot.tracks.filter { $0.target == .layer(layer.id) }.flatMap(\.keyframes).map(\.frame))
                }
                trackRow("Performance", markers: shot.performanceBeats.map(\.frame))
                ForEach(shot.audioClips) { clip in
                    trackRow(clip.name, markers: [], span: clip.startFrame..<(clip.startFrame + clip.frameCount))
                }
                trackRow("Dialogue", markers: shot.dialogueCues.map(\.startFrame))
                trackRow("Visemes", markers: shot.dialogueCues.flatMap(\.visemes).map(\.frame))
            }.padding(8)
        }
    }

    private func trackRow(_ title: String, markers: [Int], span: Range<Int>? = nil) -> some View {
        HStack(spacing: 0) {
            Text(title).font(.caption).lineLimit(1).frame(width: 120, alignment: .leading)
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.white.opacity(0.035))
                if let span {
                    Rectangle().fill(StudioTheme.accent.opacity(0.35)).frame(width: CGFloat(span.count) * pixelsPerFrame).offset(x: CGFloat(span.lowerBound) * pixelsPerFrame)
                }
                ForEach(Array(Set(markers)).sorted(), id: \.self) { frame in
                    Image(systemName: "diamond.fill").font(.system(size: 7)).foregroundStyle(StudioTheme.accent).offset(x: CGFloat(frame) * pixelsPerFrame)
                }
                Rectangle().fill(.white).frame(width: 1).offset(x: CGFloat(playhead) * pixelsPerFrame)
            }
            .frame(width: CGFloat(shot.frameCount) * pixelsPerFrame, height: 28)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                playhead = min(shot.frameCount - 1, max(0, Int(value.location.x / pixelsPerFrame)))
            })
            .accessibilityLabel("\(title), frame \(playhead + 1)")
        }
    }
}

private struct TrackCurveEditor: View {
    @Binding var shot: Shot
    @Binding var playhead: Int
    @State private var trackID: UUID?
    @State private var property = "x"
    private var track: Track? { shot.tracks.first { $0.id == trackID } ?? shot.tracks.first }
    private var properties: [String] { Array(Set(track?.keyframes.flatMap { $0.values.keys } ?? [])).sorted() }

    var body: some View {
        VStack(spacing: 8) {
            if let track {
                HStack {
                    Picker("Track", selection: $trackID) {
                        Text("Select Track").tag(UUID?.none)
                        ForEach(shot.tracks) { Text($0.name).tag(Optional($0.id)) }
                    }
                    Picker("Property", selection: $property) { ForEach(properties, id: \.self) { Text($0).tag($0) } }
                    TextField("Value", value: valueBinding(track), format: .number).textFieldStyle(.roundedBorder).frame(width: 90)
                    ForEach(Interpolation.allCases, id: \.self) { interpolation in
                        Button(interpolation.rawValue == "easeInOut" ? "Ease" : interpolation.rawValue.capitalized) {
                            edit(track, value: nil, interpolation: interpolation)
                        }
                    }
                }.controlSize(.small)
                SwiftUI.Canvas { context, size in
                    let values = (0..<shot.frameCount).map { track.values(at: $0)[property] ?? 0 }
                    let lower = values.min() ?? 0
                    let upper = max(lower + 0.001, values.max() ?? 1)
                    var path = Path()
                    for (frame, value) in values.enumerated() {
                        let point = CGPoint(x: Double(frame) / Double(max(shot.frameCount - 1, 1)) * size.width, y: 8 + (1 - (value - lower) / (upper - lower)) * max(1, size.height - 16))
                        if frame == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                    context.stroke(path, with: .color(StudioTheme.accent), lineWidth: 1.5)
                    let x = Double(playhead) / Double(max(shot.frameCount - 1, 1)) * size.width
                    context.stroke(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(.white))
                }.frame(minHeight: 90)
                Text("Auto-fit · Hold / Linear / Ease interpolation · editing a value sets a grouped keyframe at the playhead.").font(.caption2).foregroundStyle(.secondary)
            } else {
                Text("No keyframes — add a Transform or Camera keyframe to edit curves.").foregroundStyle(.secondary)
            }
        }.padding(10)
        .onAppear { trackID = track?.id; property = properties.first ?? "x" }
        .onChange(of: trackID) { property = properties.first ?? "x" }
    }

    private func valueBinding(_ track: Track) -> Binding<Double> {
        Binding(get: { track.values(at: playhead)[property] ?? 0 }, set: { if $0.isFinite { edit(track, value: $0, interpolation: nil) } })
    }

    private func edit(_ track: Track, value: Double?, interpolation: Interpolation?) {
        guard let index = shot.tracks.firstIndex(where: { $0.id == track.id }) else { return }
        var values = shot.tracks[index].values(at: playhead)
        if let value { values[property] = value }
        let existing = shot.tracks[index].keyframes.first { $0.frame == playhead }
        shot.tracks[index].setKeyframe(Keyframe(frame: playhead, values: values, interpolation: interpolation ?? existing?.interpolation ?? .linear))
    }
}
