import Foundation

public enum StoreError: Error, LocalizedError {
    case corruptFile(URL, underlying: Error)
    case missingConfig(URL)

    public var isMissingConfig: Bool {
        if case .missingConfig = self { return true }
        return false
    }

    public var errorDescription: String? {
        switch self {
        case .corruptFile(let url, _):
            // The underlying decoding text is generic system wording; keep the menu line short.
            return "\(url.lastPathComponent) is not valid JSON. Fix or remove the file, then relaunch."
        case .missingConfig(let url):
            return "\(url.lastPathComponent) is missing. Create it (see \"Adding a client\" in the README), then relaunch."
        }
    }
}

public final class Store {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    var entriesURL: URL { directory.appendingPathComponent("entries.json") }
    var configURL: URL { directory.appendingPathComponent("config.json") }

    public func loadEntries() throws -> [TimeEntry] {
        try load([TimeEntry].self, from: entriesURL) ?? []
    }

    public func saveEntries(_ entries: [TimeEntry]) throws {
        try atomicWrite(entries, to: entriesURL)
    }

    public func loadConfig() throws -> Config {
        guard let config = try load(Config.self, from: configURL) else {
            throw StoreError.missingConfig(configURL)
        }
        return config
    }

    public func saveConfig(_ config: Config) throws {
        try atomicWrite(config, to: configURL)
    }

    private func load<T: Decodable>(_ type: T.Type, from url: URL) throws -> T? {
        try loadJSON(type, from: url)
    }

    func atomicWrite<T: Encodable>(_ value: T, to url: URL) throws {
        try atomicWriteJSON(value, to: url)
    }
}

/// Nil when the file is absent; throws `corruptFile` when it is present but undecodable.
func loadJSON<T: Decodable>(_ type: T.Type, from url: URL) throws -> T? {
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    let data = try Data(contentsOf: url)
    do {
        return try JSONCoding.decoder().decode(T.self, from: data)
    } catch {
        throw StoreError.corruptFile(url, underlying: error)
    }
}

func atomicWriteJSON<T: Encodable>(_ value: T, to url: URL,
                                   encoder: JSONEncoder = JSONCoding.encoder()) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)
    let data = try encoder.encode(value)
    try data.write(to: url, options: .atomic)
}
