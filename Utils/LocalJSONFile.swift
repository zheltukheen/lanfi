import Foundation

/// One JSON file next to the other LanFi stores: tolerant read, atomic write.
/// Four stores used to spell out their own encoder/decoder pair, so the date
/// strategy and the atomic write option could drift between them.
struct LocalJSONFile<Value: Codable> {
    enum Dates {
        case millisecondsSince1970
        case iso8601
    }

    let url: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL, dates: Dates = .millisecondsSince1970, pretty: Bool = false, sortedKeys: Bool = false) {
        self.url = url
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

    func load() -> Value? {
        decode(Value.self)
    }

    /// Throwing read for a store whose caller must see a malformed document.
    /// A missing file still reads as `nil`.
    func read() throws -> Value? {
        guard let data = data() else { return nil }
        return try decoder.decode(Value.self, from: data)
    }

    /// The file's bytes, and a decode of them into another shape. A store with
    /// a legacy on-disk format needs one decoder, not its own second one.
    func data() -> Data? {
        try? Data(contentsOf: url)
    }

    func decode<T: Decodable>(_ type: T.Type) -> T? {
        guard let data = data() else { return nil }
        return try? decoder.decode(type, from: data)
    }

    /// Silent write: a store whose caller cannot act on a failure uses this.
    func save(_ value: Value) {
        try? write(value)
    }

    /// Throwing write for a store whose caller must know that the file did not
    /// land. `save` above would hide it.
    func write(_ value: Value) throws {
        let data = try encoder.encode(value)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}
