import Foundation

public struct RegisteredFolder: Codable, Equatable {
    public var path: String

    public init(path: String) {
        self.path = path
    }
}

/// App-level list of client folders. The folder path is the client's identity.
public struct Registry: Codable, Equatable {
    public var engagements: [RegisteredFolder]
    public var lastUsedPath: String?
    /// The one shared workstream list offered for every client.
    public var workstreams: [String]

    public init(engagements: [RegisteredFolder], lastUsedPath: String?, workstreams: [String]) {
        self.engagements = engagements
        self.lastUsedPath = lastUsedPath
        self.workstreams = workstreams
    }

    /// Standardized absolute path with `~` expanded and no trailing slash.
    public static func normalize(_ path: String) -> String {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL.path
    }

    /// Normalized, de-duplicated, in file order.
    public var uniquePaths: [String] {
        var seen = Set<String>()
        return engagements.map { Registry.normalize($0.path) }.filter { seen.insert($0).inserted }
    }

    /// First-launch registry: registers `legacyFolder` only if it already holds entries.json.
    public static func initial(legacyFolder: URL, fileManager: FileManager = .default) -> Registry {
        let hasEntries = fileManager.fileExists(
            atPath: legacyFolder.appendingPathComponent("entries.json").path)
        let configURL = legacyFolder.appendingPathComponent("config.json")
        let workstreams = (try? loadJSON(Config.self, from: configURL))?.workstreams
            ?? Config.default.workstreams!
        let path = normalize(legacyFolder.path)
        return Registry(engagements: hasEntries ? [RegisteredFolder(path: path)] : [],
                        lastUsedPath: hasEntries ? path : nil,
                        workstreams: workstreams)
    }
}
