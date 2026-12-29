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

    /// First-launch registry: no clients yet, and the default workstream list.
    public static func initial() -> Registry {
        Registry(engagements: [], lastUsedPath: nil, workstreams: Config.default.workstreams ?? [])
    }
}
