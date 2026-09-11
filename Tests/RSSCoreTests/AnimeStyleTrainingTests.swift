import Foundation
import Testing
@testable import RSSCore

@Test func animeStyleDatasetRequiresPairedCaptions() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    for index in 0..<12 {
        FileManager.default.createFile(atPath: root.appending(path: "\(index).png").path, contents: Data())
        try "caption \(index)".write(to: root.appending(path: "\(index).txt"), atomically: true, encoding: .utf8)
    }
    FileManager.default.createFile(atPath: root.appending(path: "missing.jpg").path, contents: Data())

    let report = try AnimeStyleDatasetReport.inspect(root)
    #expect(report.imageCount == 13)
    #expect(report.pairedCount == 12)
    #expect(report.missingCaptions == ["missing"])
    #expect(!report.isSmokeReady)
}
