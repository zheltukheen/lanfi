import Foundation

struct NetworkAnnotation: Codable, Equatable {
    var alias: String = ""
    var notes: String = ""
    var tags: [String] = []
    var colorHex: String?
    var updatedAt: Date = .distantPast

    var isEmpty: Bool {
        alias.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && tags.isEmpty
            && (colorHex ?? "").isEmpty
    }

    var displayAlias: String? {
        let value = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

/// An in-memory annotation set with no disk access. Archive sessions keep
/// their own overlay so browsing or editing an old scan never writes to the
/// live `AnnotationStore`.
struct AnnotationOverlay: Equatable {
    private(set) var values: [String: NetworkAnnotation]

    init(_ values: [String: NetworkAnnotation] = [:]) {
        self.values = values
    }

    func annotation(for id: String) -> NetworkAnnotation {
        values[id] ?? NetworkAnnotation()
    }

    mutating func update(_ annotation: NetworkAnnotation, for id: String) {
        if annotation.isEmpty {
            values.removeValue(forKey: id)
        } else {
            var value = annotation
            value.updatedAt = Date()
            values[id] = value
        }
    }
}

final class AnnotationStore {
    typealias Writer = (_ snapshot: [String: NetworkAnnotation], _ url: URL) throws -> Void

    private struct State {
        var annotations: [String: NetworkAnnotation]
        var revision: UInt64 = 0
        var persistedRevision: UInt64 = 0
        var scheduledToken: UInt64 = 0
        var pending: DispatchWorkItem?
        var lastError: Error?
    }

    private let fileURL: URL
    private let queue = DispatchQueue(label: "ru.zheltukheen.LanFi.annotations")
    private let queueKey = DispatchSpecificKey<UInt8>()
    private let debounce: DispatchTimeInterval
    private let writer: Writer
    private var state: State

    init(
        directory: URL? = nil,
        debounce: DispatchTimeInterval = .milliseconds(500),
        writer: Writer? = nil
    ) {
        fileURL = LanFiPaths.support(override: directory)
            .appendingPathComponent("annotations.json")
        self.debounce = debounce
        self.writer = writer ?? Self.writeAtomically
        state = State(annotations: Self.load(from: fileURL))
        queue.setSpecific(key: queueKey, value: 1)
    }

    var annotations: [String: NetworkAnnotation] {
        onQueue { state.annotations }
    }

    func annotation(for id: String) -> NetworkAnnotation {
        onQueue { state.annotations[id] ?? NetworkAnnotation() }
    }

    func update(_ annotation: NetworkAnnotation, for id: String) {
        let apply = { [weak self] in
            guard let self else { return }
            if annotation.isEmpty {
                self.state.annotations.removeValue(forKey: id)
            } else {
                var value = annotation
                value.updatedAt = Date()
                self.state.annotations[id] = value
            }
            self.state.revision &+= 1
            self.scheduleSaveLocked()
        }
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            apply()
        } else {
            queue.async(execute: apply)
        }
    }

    /// Writes every revision queued so far and throws when the latest snapshot
    /// could not be stored. A failed write stays dirty for the next attempt.
    func flush() throws {
        try onQueue { try flushLocked() }
    }

    // MARK: Queue ownership

    private func onQueue<T>(_ body: () throws -> T) rethrows -> T {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            return try body()
        }
        return try queue.sync(execute: body)
    }

    private func scheduleSaveLocked() {
        cancelScheduledSaveLocked()
        let token = state.scheduledToken
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.state.scheduledToken == token else { return }
            self.state.pending = nil
            _ = self.persistLatestLocked()
        }
        state.pending = item
        queue.asyncAfter(deadline: .now() + debounce, execute: item)
    }

    private func cancelScheduledSaveLocked() {
        state.pending?.cancel()
        state.pending = nil
        state.scheduledToken &+= 1
    }

    private func flushLocked() throws {
        cancelScheduledSaveLocked()
        guard state.persistedRevision < state.revision else { return }
        if let error = persistLatestLocked() {
            throw error
        }
    }

    @discardableResult
    private func persistLatestLocked() -> Error? {
        guard state.persistedRevision < state.revision else { return nil }
        let target = state.revision
        let snapshot = state.annotations
        do {
            try writer(snapshot, fileURL)
            state.persistedRevision = target
            state.lastError = nil
            return nil
        } catch {
            state.lastError = error
            return error
        }
    }

    private static func writeAtomically(
        _ snapshot: [String: NetworkAnnotation], to url: URL
    ) throws {
        try LocalJSONFile<[String: NetworkAnnotation]>(url: url, dates: .iso8601, pretty: true)
            .write(snapshot)
    }

    private static func load(from url: URL) -> [String: NetworkAnnotation] {
        LocalJSONFile<[String: NetworkAnnotation]>(url: url, dates: .iso8601, pretty: true)
            .load() ?? [:]
    }
}
