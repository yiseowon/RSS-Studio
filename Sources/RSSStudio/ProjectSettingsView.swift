import RSSCore
import SwiftUI

struct ProjectSettingsView: View {
    @Binding var project: RSSProject
    @Environment(\.dismiss) private var dismiss

    private var canChangeFrameRate: Bool {
        project.shots.allSatisfy {
            $0.tracks.isEmpty && $0.xSheet.exposures.isEmpty && $0.constraints.isEmpty
                && $0.audioClips.isEmpty && $0.dialogueCues.isEmpty && $0.takes.isEmpty && $0.performanceBeats.isEmpty
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Project Settings").font(.title2.bold())
                Text("Production defaults shared by every shot.").foregroundStyle(.secondary)
            }

            Form {
                TextField("Project Name", text: $project.name)
                Picker("Canvas", selection: $project.canvas) {
                    Text("HD · 1920 × 1080").tag(Canvas(width: 1920, height: 1080))
                    Text("HD Ready · 1280 × 720").tag(Canvas(width: 1280, height: 720))
                    Text("Square · 1080 × 1080").tag(Canvas(width: 1080, height: 1080))
                }
                Picker("Frame Rate", selection: frameRateBinding) {
                    Text("24 fps · Animation").tag(24)
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
                .disabled(!canChangeFrameRate)
            }
            .formStyle(.grouped)

            if !canChangeFrameRate {
                Label("Frame rate is locked after timeline, audio, dialogue, or Takes are created.", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text("\(project.shots.count) shots · \(project.canvas.width) × \(project.canvas.height) · \(Int(project.frameRate.value)) fps")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 540)
    }

    private var frameRateBinding: Binding<Int> {
        Binding(
            get: { Int(project.frameRate.value) },
            set: { newRate in
                let oldRate = project.frameRate.value
                guard Double(newRate) != oldRate else { return }
                for index in project.shots.indices {
                    let seconds = Double(project.shots[index].frameCount) / oldRate
                    project.shots[index].resize(to: Int((seconds * Double(newRate)).rounded()))
                }
                project.frameRate = FrameRate(newRate)
            }
        )
    }
}
