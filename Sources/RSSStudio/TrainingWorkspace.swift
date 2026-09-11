import AppKit
import RSSCore
import SwiftUI

struct TrainingWorkspace: View {
    let developmentRoot: URL
    @Binding var activeTask: StudioTaskProgress?
    @Binding var operationTask: Task<Void, Never>?
    @Binding var status: String
    @State private var datasetURL: URL?
    @State private var report: AnimeStyleDatasetReport?
    @State private var outputURL: URL?

    private var runtime: AnimeStyleTrainingRuntime { .resolve(developmentRoot: developmentRoot) }
    private var pilotRoot: URL { developmentRoot.appending(path: "pilot-output") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("RSS Anime Core").font(.title2.weight(.semibold))
                        Text("작화 레퍼런스를 로컬에서 학습해 Style Bible에 사용할 어댑터를 만듭니다.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label(runtime.isReady ? "학습 준비됨" : "설정 필요", systemImage: runtime.isReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(runtime.isReady ? StudioTheme.ice : .orange)
                }

                HStack(spacing: 12) {
                    readinessCard(title: "학습기", ready: runtime.isTrainerReady, detail: "MFLUX · Apple Silicon")
                    readinessCard(title: "기반 모델", ready: runtime.isModelReady, detail: "FLUX.2 Klein Base 4B")
                    readinessCard(title: "검증된 설정", ready: true, detail: "512px · rank 8 · 120회")
                }

                GroupBox("1. 학습 데이터") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(datasetURL?.lastPathComponent ?? "데이터 폴더를 선택하세요").font(.headline)
                                Text("이미지마다 같은 이름의 .txt 캡션이 필요합니다.").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("폴더 선택…", systemImage: "folder.badge.plus", action: chooseDataset)
                        }
                        if let report {
                            Divider()
                            HStack(spacing: 24) {
                                metric("이미지", report.imageCount)
                                metric("학습 가능", report.pairedCount)
                                metric("캡션 누락", report.missingCaptions.count)
                                Spacer()
                                Text(report.isPilotReady ? "본 학습 권장량 충족" : report.isSmokeReady ? "파일럿 실행 가능 · 본 학습은 200장 권장" : "최소 12쌍 필요")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(report.isSmokeReady ? StudioTheme.ice : .orange)
                            }
                        }
                    }.padding(8)
                }

                GroupBox("2. 파일럿 학습") {
                    HStack(spacing: 12) {
                        Button("120회 학습 시작", systemImage: "play.fill", action: startTraining)
                            .buttonStyle(PrismProminentButtonStyle())
                            .disabled(activeTask != nil || report?.isSmokeReady != true || !runtime.isReady)
                        if activeTask != nil { Button("취소") { operationTask?.cancel() } }
                        if let outputURL { Button("결과 폴더 열기", systemImage: "folder") { NSWorkspace.shared.open(outputURL) } }
                        Spacer()
                        Text("기준 머신 예상 10분 내외").font(.caption).foregroundStyle(.secondary)
                    }.padding(8)
                }

                if FileManager.default.fileExists(atPath: pilotRoot.path) {
                    GroupBox("검증 결과") {
                        HStack(spacing: 14) {
                            resultPreview("학습 전", "eval/base.png")
                            Image(systemName: "arrow.right").foregroundStyle(StudioTheme.ice)
                            resultPreview("120회 · 강도 1.6", "eval/lora-120-scale-1.6.png")
                            VStack(alignment: .leading, spacing: 8) {
                                Label("중단 후 재개 성공", systemImage: "checkmark.circle.fill")
                                Label("120회 체크포인트 생성", systemImage: "checkmark.circle.fill")
                                Label("새 구도 A/B 차이 확인", systemImage: "checkmark.circle.fill")
                                Button("검증 폴더 열기", systemImage: "folder") { NSWorkspace.shared.open(pilotRoot) }
                            }
                            .font(.callout).foregroundStyle(StudioTheme.ice)
                            Spacer()
                        }.padding(8)
                    }
                }
            }
            .padding(22)
        }
    }

    private func readinessCard(title: String, ready: Bool, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack { Text(title).font(.headline); Spacer(); Image(systemName: ready ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ready ? StudioTheme.ice : .orange) }
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(StudioTheme.raisedPanel, in: RoundedRectangle(cornerRadius: 10))
    }

    private func metric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text("\(value)").font(.title3.monospacedDigit().weight(.semibold)); Text(title).font(.caption).foregroundStyle(.secondary) }
    }

    private func resultPreview(_ title: String, _ relativePath: String) -> some View {
        let url = pilotRoot.appending(path: relativePath)
        return VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.medium))
            if let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: 256, height: 144).background(.black).clipShape(RoundedRectangle(cornerRadius: 7))
            }
        }
    }

    private func chooseDataset() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        datasetURL = url
        do { report = try AnimeStyleDatasetReport.inspect(url); status = "학습 데이터 검사 완료" }
        catch { report = nil; status = error.localizedDescription }
    }

    private func startTraining() {
        guard let datasetURL else { return }
        do {
            let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let output = support.appending(path: "RSS Studio/Training/\(ISO8601DateFormatter().string(from: .now).replacingOccurrences(of: ":", with: "-"))")
            outputURL = output
            activeTask = StudioTaskProgress(title: "RSS Anime Core 학습", detail: "120회 파일럿 · 체크포인트 60회마다 저장", startedAt: .now, expectedSeconds: 600)
            status = "작화 학습 중…"
            operationTask = Task {
                do {
                    _ = try await AnimeStyleTrainer(runtime: runtime).train(dataset: datasetURL, output: output)
                    status = "작화 학습 완료"
                } catch is CancellationError { status = "작화 학습 취소됨" }
                catch { status = error.localizedDescription }
                activeTask = nil
                operationTask = nil
            }
        } catch { status = error.localizedDescription }
    }
}
