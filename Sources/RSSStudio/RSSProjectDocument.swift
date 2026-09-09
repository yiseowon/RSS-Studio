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
    private var mediaSession: ProjectMediaSession?

    init(project: RSSProject = .starter) {
        self.project = project
        assets = [:]
        mediaSession = nil
    }

    init(configuration: ReadConfiguration) throws {
        let archive = try ProjectArchive(fileWrapper: configuration.file)
        project = archive.project
        assets = archive.assets
        mediaSession = archive.mediaSession
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try ProjectArchive(project: project, assets: assets).fileWrapper()
    }
}
