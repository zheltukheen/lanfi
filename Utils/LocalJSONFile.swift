import Foundation

/// File operations used by `LocalJSONFile`. Tests inject failures without
/// changing permissions, so every error path is deterministic.
struct LocalJSONFileIO {
    var exists: (URL) -> Bool
    var read: (URL) throws -> Data
    var write: (Data, URL) throws -> Void
    var remove: (URL) throws -> Void

    static let live = LocalJSONFileIO(
        exists: { FileManager.default.fileExists(atPath: $0.path) },
        read: { url in
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
                isDirectory.boolValue
            {
                throw LocalJSONFileError.readFailed("The path is a directory.")
            }
            return try Data(contentsOf: url)
        },
        write: { data, url in
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        },
        remove: { url in
            try FileManager.default.removeItem(at: url)
        }
    )
}

enum LocalJSONFileError: LocalizedError, Equatable {
    case notFound
    case readFailed(String)
    case invalidJSON(String)
    case unsupportedVersion(found: Int, supported: Int)
    case writeFailed(String)
    case deleteFailed(String)
    case unreadableFileNotOverwritten

    var errorDescription: String? {
        switch self {
        case .notFound:
            return String(localized: "The file is missing.")
        case .readFailed(let reason):
            return String(format: String(localized: "Could not read the file: %@"), reason)
        case .invalidJSON(let reason):
            return String(format: String(localized: "The file does not contain valid JSON: %@"), reason)
        case .unsupportedVersion(let found, let supported):
            return String(
                format: String(localized: "The file uses unsupported format version %lld (supported: %lld)."),
                found, supported)
        case .writeFailed(let reason):
            return String(format: String(localized: "Could not write the file: %@"), reason)
        case .deleteFailed(let reason):
            return String(format: String(localized: "Could not delete the file: %@"), reason)
        case .unreadableFileNotOverwritten:
            return String(localized: "The saved file could not be read and was not overwritten.")
        }
    }
}

/// One JSON file next to the other LanFi stores: typed read errors, atomic write.
/// The date strategy and the optional format version are shared, so stores cannot
/// drift apart or overwrite a damaged file as an empty list.
struct LocalJSONFile<Value: Codable> {
    enum Dates {
        case millisecondsSince1970
        case iso8601
    }

    private struct Envelope<Payload: Codable>: Codable {
        let schemaVersion: Int
        let payload: Payload
    }

    let url: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let version: Int?
    private let io: LocalJSONFileIO

    init(
        url: URL, dates: Dates = .millisecondsSince1970, pretty: Bool = false,
        sortedKeys: Bool = false, version: Int? = nil, io: LocalJSONFileIO = .live
    ) {
        self.url = url
        self.version = version
        self.io = io
        switch dates {
        case .millisecondsSince1970:
            encoder.dateEncodingStrategy = .millisecondsSince1970
            decoder.dateDecodingStrategy = .millisecondsSince1970
        case .iso8601:
            encoder.dateEncodingStrategy = .iso8601
            decoder.dateDecodingStrategy = .iso8601
        }
        if pretty {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        } else if sortedKeys {
            encoder.outputFormatting = [.sortedKeys]
        }
    }

    var path: String { url.path }

    /// Tolerant read for optional caches. Tries a plain legacy document too.
    func load() -> Value? {
        (try? read()) ?? nil
    }

    /// Typed read for user data. A missing file returns `nil`; a refused read,
    /// malformed JSON and an unsupported version throw different errors.
    func read() throws -> Value? {
        guard io.exists(url) else { return nil }
        let data: Data
        do {
            data = try io.read(url)
        } catch let error as LocalJSONFileError {
            throw error
        } catch {
            throw LocalJSONFileError.readFailed(error.localizedDescription)
        }
        guard let version else {
            return try decode(Value.self, from: data)
        }
        do {
            let object = try JSONSerialization.jsonObject(with: data)
            guard let dictionary = object as? [String: Any], dictionary["schemaVersion"] != nil else {
                return try decode(Value.self, from: data)
            }
        } catch let error as LocalJSONFileError {
            throw error
        } catch {
            throw LocalJSONFileError.invalidJSON(error.localizedDescription)
        }
        let envelope: Envelope<Value>
        do {
            envelope = try decoder.decode(Envelope<Value>.self, from: data)
        } catch let error as LocalJSONFileError {
            throw error
        } catch {
            throw LocalJSONFileError.invalidJSON(error.localizedDescription)
        }
        guard envelope.schemaVersion == version else {
            throw LocalJSONFileError.unsupportedVersion(
                found: envelope.schemaVersion, supported: version)
        }
        return envelope.payload
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch let error as LocalJSONFileError {
            throw error
        } catch {
            throw LocalJSONFileError.invalidJSON(error.localizedDescription)
        }
    }

    /// The file's bytes, and a decode of them into another shape. A store with
    /// a legacy on-disk format needs one decoder, not its own second one.
    func data() -> Data? {
        guard io.exists(url) else { return nil }
        return try? io.read(url)
    }

    func decode<T: Decodable>(_ type: T.Type) -> T? {
        guard let data = data() else { return nil }
        return try? decoder.decode(type, from: data)
    }

    /// Silent write: a store whose caller cannot act on a failure uses this.
    func save(_ value: Value) {
        try? write(value)
    }

    /// The encoded bytes, so a caller can stage a related file before the
    /// atomic JSON commit.
    func encodedData(for value: Value) throws -> Data {
        do {
            if let version {
                return try encoder.encode(Envelope(schemaVersion: version, payload: value))
            }
            return try encoder.encode(value)
        } catch {
            throw LocalJSONFileError.writeFailed(error.localizedDescription)
        }
    }

    /// Throwing write for a store whose caller must know that the file did not
    /// land.
    func write(_ value: Value) throws {
        let data = try encodedData(for: value)
        do {
            try io.write(data, url)
        } catch let error as LocalJSONFileError {
            throw error
        } catch {
            throw LocalJSONFileError.writeFailed(error.localizedDescription)
        }
    }

    /// Deletes the file; a missing file returns `false`, a refused delete throws.
    @discardableResult
    func remove() throws -> Bool {
        guard io.exists(url) else { return false }
        do {
            try io.remove(url)
            return true
        } catch let error as LocalJSONFileError {
            throw error
        } catch {
            throw LocalJSONFileError.deleteFailed(error.localizedDescription)
        }
    }

    /// Silent delete for optional caches.
    func clear() {
        try? remove()
    }
}
