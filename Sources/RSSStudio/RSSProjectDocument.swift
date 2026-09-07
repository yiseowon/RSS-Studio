import RSSCore
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let rssProject = UTType(exportedAs: "dev.rssstudio.project", conformingTo: .package)
}

struct RSSProjectDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.rssProject, .json]
    var project: RSSProject
    var assets: [String: Data]

    init(project: RSSProject = .starter) {
        self.project = project
        assets = [:]
    }

    init(configuration: ReadConfiguration) throws {
        let archive = try ProjectArchive(fileWrapper: configuration.file)
        project = archive.project
        assets = archive.assets
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try ProjectArchive(project: project, assets: assets).fileWrapper()
    }
}
