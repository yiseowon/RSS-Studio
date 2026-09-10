import AppKit
import AVFoundation
import Foundation
import Testing
@testable import RSSCore

// Explicit opt-in: runs the installed MLX anime-video restoration backend.
@Test(.enabled(if: ProcessInfo.processInfo.environment["RSS_LIVE_FINISH"] == "1"))
func realESRGANMLXVideoFinishing() async throws {
    let runtime = RealESRGANMLXRuntime.resolve()
    #expect(runtime.isReady)
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 36, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.setColor(.systemBlue, atX: 24, y: 18)
    let still = root.appending(path: "still.png")
    try bitmap.representation(using: .png, properties: [:])!.write(to: still)
    let sourceMovie = root.appending(path: "source.mov")
    let (status, log) = try ProcessExecution.run(runtime.ffmpegURL, arguments: ["-y", "-loop", "1", "-i", still.path, "-frames:v", "5", "-r", "24", "-pix_fmt", "yuv420p", sourceMovie.path])
    #expect(status == 0, Comment(rawValue: log))

    let output = root.appending(path: "finished.mov")
    let finisher = RealESRGANMLXVideoFinisher(runtime: runtime)
    try await cancellableWorker {
        try finisher.finish(.init(inputURL: sourceMovie, outputURL: output, canvas: .init(width: 128, height: 72), frameRate: 24))
    }

    let asset = AVURLAsset(url: output)
    let track = try #require(await asset.loadTracks(withMediaType: .video).first)
    let size = try await track.load(.naturalSize)
    #expect(Int(size.width) == 128)
    #expect(Int(size.height) == 72)
}
