import Foundation
import SwiftUI
import LanFiCore

/// Holds the carrier draft and the last check result. A check captures its
/// carrier before awaiting DNS, and the result stays labelled with that
/// carrier even if the picker changes while the check is in flight.
@MainActor
final class WiFiCallingToolModel: ObservableObject {
    @Published var presetID = WiFiCallingCarrier.presets.first?.id ?? "" {
        didSet { if oldValue != presetID { carrierSelectionChanged() } }
    }
    @Published var useCustom = false {
        didSet { if oldValue != useCustom { carrierSelectionChanged() } }
    }
    @Published var customMCC = "" {
        didSet { if oldValue != customMCC { carrierSelectionChanged() } }
    }
    @Published var customMNC = "" {
        didSet { if oldValue != customMNC { carrierSelectionChanged() } }
    }
    @Published private(set) var results: [WiFiCallingDNSResult] = []
    @Published private(set) var resultCarrier: WiFiCallingCarrier?
    @Published private(set) var checkedAt: Date?
    @Published private(set) var isChecking = false
    @Published var errorMessage: String?

    private let resolver: ([String]) async -> [WiFiCallingDNSResult]
    private var task: Task<Void, Never>?
    /// Bumped on start and clear so a cancelled check cannot update results
    /// for a newer carrier or a cleared page.
    private var runID = 0

    init(
        resolver: @escaping ([String]) async -> [WiFiCallingDNSResult] = {
            await WiFiCallingProbe.resolve(hosts: $0)
        }
    ) {
        self.resolver = resolver
    }

    var preset: WiFiCallingCarrier? {
        WiFiCallingCarrier.presets.first { $0.id == presetID }
    }

    var customCarrier: WiFiCallingCarrier? {
        let mcc = customMCC.trimmingCharacters(in: .whitespaces)
        let mnc = customMNC.trimmingCharacters(in: .whitespaces)
        guard WiFiCallingCarrier.isValid(mcc: mcc, mnc: mnc) else { return nil }
        return WiFiCallingCarrier(
            name: String(localized: "Custom carrier"), country: "—", mcc: mcc, mnc: mnc)
    }

    var carrier: WiFiCallingCarrier? { useCustom ? customCarrier : preset }

    func check() {
        guard let carrier, !isChecking else { return }
        isChecking = true
        errorMessage = nil
        results = []
        resultCarrier = carrier
        checkedAt = nil
        runID += 1
        let current = runID
        let hosts = carrier.hosts
        let resolver = self.resolver
        task = Task { [weak self] in
            let found = await resolver(hosts)
            guard let self, self.runID == current else { return }
            self.results = found
            self.resultCarrier = carrier
            self.checkedAt = Date()
            self.isChecking = false
            self.task = nil
            if found.allSatisfy({ !$0.resolved }) {
                self.errorMessage = String(localized: "No ePDG name resolved on this network.")
            }
        }
    }

    func clearResults() {
        runID += 1
        task?.cancel()
        task = nil
        results = []
        resultCarrier = nil
        checkedAt = nil
        errorMessage = nil
        isChecking = false
    }

    private func carrierSelectionChanged() {
        if isChecking {
            // Hide the previous carrier's output. The in-flight check still
            // finishes with its own captured carrier label, not the new one.
            results = []
            resultCarrier = nil
            checkedAt = nil
            errorMessage = nil
            return
        }
        clearResults()
    }
}
