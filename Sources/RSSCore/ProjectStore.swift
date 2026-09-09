import Foundation

public enum ProjectStoreError: LocalizedError {
    case unsupportedSchema(Int)
    case missingProjectFile
    case missingAsset(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let version): "Unsupported project schema version: \(version)"
        case .missingProjectFile: "The project package does not contain project.json."
        case .missingAsset(let path): "The project package is missing \(path)."
        }
    }
}

public final class ProjectMediaSession: @unchecked Sendable {
    public let directory: URL

    public init(directory: URL = FileManager.default.temporaryDirectory.appending(path: "RSSMedia-\(UUID())", directoryHint: .isDirectory)) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }
}

public struct ProjectArchive: Sendable {
    public var project: RSSProject
    public var assets: [String: Data]
    public var mediaSession: ProjectMediaSession?

    public init(project: RSSProject, assets: [String: Data] = [:]) {
        self.project = project
        self.assets = assets
        mediaSession = nil
    }

    public init(fileWrapper: FileWrapper) throws {
        mediaSession = nil
        if fileWrapper.isRegularFile, let data = fileWrapper.regularFileContents {
            project = try ProjectStore().decode(data)
            assets = [:]
            try validateAssets()
            return
        }
        guard let children = fileWrapper.fileWrappers,
              let projectFile = children["project.json"], projectFile.isRegularFile,
              let projectData = projectFile.regularFileContents else {
            throw ProjectStoreError.missingProjectFile
        }
        project = try ProjectStore().decode(projectData)
        let media = children["Takes"]?.fileWrappers ?? [:]
        let session = try ProjectMediaSession()
        mediaSession = session
        let cache = session.directory
        for s in project.shots.indices {
            for t in project.shots[s].takes.indices {
                if project.shots[s].takes[t].status == .rendering || project.shots[s].takes[t].status == .queued {
                    project.shots[s].takes[t].status = .failed
                    project.shots[s].takes[t].notes = "Interrupted before completion. Retry this Take."
                }
                guard let path = project.shots[s].takes[t].outputRelativePath, path.hasPrefix("Takes/") else { continue }
                let name = URL(filePath: path).lastPathComponent
                guard path == "Takes/\(name)", let file = media[name], file.isRegularFile else { throw ProjectStoreError.missingAsset(path) }
                let url = cache.appending(path: name)
                try file.write(to: url, options: .atomic, originalContentsURL: nil)
                project.shots[s].takes[t].outputRelativePath = url.path
            }
        }
        assets = children["Assets"]?.fileWrappers?.reduce(into: [:]) { result, entry in
            if entry.value.isRegularFile, let data = entry.value.regularFileContents { result[entry.key] = data }
        } ?? [:]
        try validateAssets()
    }

    public func fileWrapper() throws -> FileWrapper {
        try validateAssets()
        var storedProject = project
        var movies: [String: FileWrapper] = [:]
        for s in storedProject.shots.indices {
            for t in storedProject.shots[s].takes.indices {
                let take = storedProject.shots[s].takes[t]
                guard let path = take.outputRelativePath else { continue }
                guard FileManager.default.fileExists(atPath: path) else { throw ProjectStoreError.missingAsset(path) }
                let url = URL(filePath: path)
                let name = "\(storedProject.shots[s].id)-\(take.id).\(url.pathExtension.isEmpty ? "mov" : url.pathExtension)"
                let wrapper = try FileWrapper(url: url, options: .immediate)
                guard wrapper.isRegularFile else { throw ProjectStoreError.missingAsset(path) }
                wrapper.preferredFilename = name
                movies[name] = wrapper
                storedProject.shots[s].takes[t].outputRelativePath = "Takes/\(name)"
            }
        }
        let usedNames = Set(assetReferences.map { URL(filePath: $0.relativePath).lastPathComponent })
        let assetFiles = assets.filter { usedNames.contains($0.key) }.mapValues { FileWrapper(regularFileWithContents: $0) }
        return FileWrapper(directoryWithFileWrappers: [
            "project.json": FileWrapper(regularFileWithContents: try ProjectStore().encode(storedProject)),
            "Takes": FileWrapper(directoryWithFileWrappers: movies),
            "Assets": FileWrapper(directoryWithFileWrappers: assetFiles)
        ])
    }

    private func validateAssets() throws {
        for reference in assetReferences {
            let name = URL(filePath: reference.relativePath).lastPathComponent
            guard reference.relativePath == "Assets/\(name)", assets[name] != nil else {
                throw ProjectStoreError.missingAsset(reference.relativePath)
            }
        }
    }

    private var assetReferences: [AssetReference] {
        var references: [AssetReference] = []
        for character in project.characters {
            references += character.references.map(\.asset)
            references += character.structuredAsset.semanticLayers
            references += [character.structuredAsset.depth, character.structuredAsset.rig, character.structuredAsset.mesh].compactMap { $0 }
        }
        for location in project.locations {
            references += location.references.map(\.asset)
            references += [location.layout, location.depth].compactMap { $0 }
        }
        for dimension in project.style.dimensions { references += dimension.references.map(\.asset) }
        for shot in project.shots {
            references += shot.layers.compactMap(\.source)
            references += shot.layers.compactMap(\.mask)
            references += shot.layers.compactMap(\.depth)
            references += shot.layers.compactMap(\.imageEditRecipe?.reference)
            references += shot.layers.compactMap(\.imageEditRecipe?.source)
            references += shot.layers.compactMap(\.imageEditRecipe?.styleReference)
            references += shot.layers.compactMap(\.imageEditRecipe?.secondaryReference)
            references += shot.xSheet.exposures.compactMap(\.drawing)
            references += shot.audioClips.map(\.source)
            for plan in shot.takes.compactMap(\.renderPlan) {
                references += plan.layers.compactMap(\.source)
                references += plan.layers.compactMap(\.mask)
                references += plan.layers.compactMap(\.depth)
                references += plan.xSheet.exposures.compactMap(\.drawing)
                references += plan.audioClips.map(\.source)
                for character in plan.characters {
                    references += character.references.map(\.asset)
                    references += character.structuredAsset.semanticLayers
                    references += [character.structuredAsset.depth, character.structuredAsset.rig, character.structuredAsset.mesh].compactMap { $0 }
                }
                for location in plan.locations {
                    references += location.references.map(\.asset)
                    references += [location.layout, location.depth].compactMap { $0 }
                }
                for dimension in plan.style.dimensions { references += dimension.references.map(\.asset) }
            }
        }
        return references
    }
}

public struct ProjectStore: Sendable {
    public init() {}

    public func load(from url: URL) throws -> RSSProject {
        try decode(Data(contentsOf: url))
    }

    public func decode(_ data: Data) throws -> RSSProject {
        let project = try JSONDecoder.rss.decode(RSSProject.self, from: data)
        guard project.schemaVersion == RSSProject.currentSchemaVersion else {
            throw ProjectStoreError.unsupportedSchema(project.schemaVersion)
        }
        try project.validate()
        return project
    }

    public func save(_ project: RSSProject, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encode(project).write(to: url, options: .atomic)
    }

    public func encode(_ project: RSSProject) throws -> Data {
        try project.validate()
        return try JSONEncoder.rss.encode(project)
    }
}

extension JSONEncoder {
    static var rss: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var rss: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
