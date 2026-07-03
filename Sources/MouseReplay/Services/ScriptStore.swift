import Foundation

enum ScriptStoreError: LocalizedError {
    case scriptNotFound
    case duplicateName

    var errorDescription: String? {
        switch self {
        case .scriptNotFound:
            return "Script not found."
        case .duplicateName:
            return "A script with that name already exists."
        }
    }
}

final class ScriptStore {
    let scriptsDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(scriptsDirectory: URL? = nil) {
        if let scriptsDirectory {
            self.scriptsDirectory = scriptsDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.scriptsDirectory = appSupport
                .appendingPathComponent("MouseReplay", isDirectory: true)
                .appendingPathComponent("scripts", isDirectory: true)
        }

        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: scriptsDirectory, withIntermediateDirectories: true)
    }

    func loadSummaries() -> [ScriptSummary] {
        do {
            try ensureDirectory()
            let urls = try FileManager.default.contentsOfDirectory(
                at: scriptsDirectory,
                includingPropertiesForKeys: nil
            )
                .filter { $0.pathExtension.lowercased() == "json" }

            return urls.map { url in
                do {
                    let script = try load(url: url)
                    return ScriptSummary(
                        id: script.id,
                        name: script.name,
                        eventCount: script.events.count,
                        durationMilliseconds: script.durationMilliseconds,
                        createdAt: script.createdAt,
                        fileURL: url,
                        isCorrupt: false,
                        corruptReason: nil
                    )
                } catch {
                    return .corrupt(fileURL: url, reason: error.localizedDescription)
                }
            }
            .sorted { left, right in
                if left.isCorrupt != right.isCorrupt {
                    return !left.isCorrupt
                }
                return left.createdAt > right.createdAt
            }
        } catch {
            return []
        }
    }

    func load(id: UUID) throws -> MouseScript {
        guard let summary = loadSummaries().first(where: { $0.id == id && !$0.isCorrupt }) else {
            throw ScriptStoreError.scriptNotFound
        }
        return try load(url: summary.fileURL)
    }

    func load(url: URL) throws -> MouseScript {
        let data = try Data(contentsOf: url)
        let script = try decoder.decode(MouseScript.self, from: data)
        guard script.version == 1 else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Unsupported script version \(script.version)"))
        }
        return script
    }

    @discardableResult
    func save(_ script: MouseScript) throws -> URL {
        try ensureDirectory()
        let fileName = "\(FileNameSanitizer.sanitize(script.name))-\(script.id.uuidString).json"
        let url = scriptsDirectory.appendingPathComponent(fileName)
        let data = try encoder.encode(script)
        try data.write(to: url, options: .atomic)
        return url
    }

    func rename(id: UUID, to newName: String) throws {
        var script = try load(id: id)
        script.name = newName
        let oldURL = loadSummaries().first(where: { $0.id == id })?.fileURL
        let newURL = try save(script)
        if let oldURL, oldURL != newURL {
            try? FileManager.default.removeItem(at: oldURL)
        }
    }

    func delete(summary: ScriptSummary) throws {
        try FileManager.default.removeItem(at: summary.fileURL)
    }
}
