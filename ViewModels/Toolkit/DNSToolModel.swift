import Foundation
import Network
import SwiftUI
import LanFiCore

// MARK: - DNS

@MainActor
final class DNSToolModel: ObservableObject {
    @Published var host = "example.com"
    @Published var tab: DNSLookupTab = .records
    @Published var type: DNSRecordType = .a
    @Published var resolverChoice = "cloudflare"
    @Published var customResolver = "1.1.1.1"
    /// Panel visibility lives in the model so the alias/back route keeps the
    /// chosen records scope and the open benchmark or resolver panel.
    @Published var showsBenchmark = false
    @Published var showsResolverSwitch = false
    @Published private(set) var result: DNSLookupResult?
    @Published private(set) var mailReport: DNSMailReport?
    @Published private(set) var isRunning = false
    @Published private(set) var comparison: DNSComparison?
    @Published private(set) var isComparing = false
    @Published var errorMessage: String?
    /// Country and network per resolved A/AAAA address, filled after the answer
    /// arrives so a slow lookup never delays the records themselves.
    @Published private(set) var annotations: [String: DNSAddressAnnotation] = [:]
    /// Short lines under the answers that explain their shape.
    @Published private(set) var notes: [DNSAnswerNote] = []

    private var task: Task<Void, Never>?
    private var enrichTask: Task<Void, Never>?
    private var comparisonTask: Task<Void, Never>?
    private var generation = 0
    private var resultRequest: DNSRequestKey?
    private var mailRequest: DNSRequestKey?

    /// Test seams: real network clients by default.
    var lookupRunner:
        @Sendable (String, DNSRecordType, DNSResolver) async throws ->
            DNSLookupResult = { host, type, resolver in
                try await UDPDNSClient().lookup(host: host, type: type, resolver: resolver)
            }
    var comparisonRunner: @Sendable (String, DNSRecordType) async -> DNSComparison = {
        host, type in
        await DNSComparisonService().compare(host: host, type: type)
    }
    var mailRunner: @Sendable (String, DNSResolver) async -> DNSMailReport = {
        domain, resolver in
        await DNSMailLookupService().lookup(domain: domain, resolver: resolver)
    }

    /// The selected resolver, or nil when the custom address is not usable.
    /// An invalid custom resolver never falls back to System.
    var resolver: DNSResolver? {
        switch resolverChoice {
        case "system": return .system
        case "google": return .google
        case "custom":
            let trimmed = customResolver.trimmingCharacters(in: .whitespacesAndNewlines)
            guard LanFiCore.IPv4Address(trimmed) != nil || IPv6Address(trimmed) != nil else {
                return nil
            }
            return DNSResolver.custom(trimmed)
        default: return .cloudflare
        }
    }

    /// The comparison only belongs to the question currently in the fields.
    var activeComparison: DNSComparison? {
        guard let comparison, let target = ToolTarget.parse(host),
            comparison.matches(host: target.host, type: type)
        else { return nil }
        return comparison
    }

    /// The lookup only belongs to the question and resolver in the fields.
    var activeResult: DNSLookupResult? {
        guard let result, let target = ToolTarget.parse(host), tab == .records,
            let resolverID = resolver?.id,
            resultRequest?.matches(
                host: target.host, type: type, resolverID: resolverID) == true
        else { return nil }
        return result
    }

    /// Name of the resolver that actually answered the visible lookup. System
    /// answers name their source instead of a generic "System".
    var activeResolverLabel: String? {
        guard let result = activeResult, let resolverID = resultRequest?.resolverID else {
            return nil
        }
        return DNSResolverSource.label(resolverID: resolverID, fallbackName: result.resolver)
    }

    /// The mail report only belongs to the domain and resolver that produced
    /// it; editing either hides it instead of showing it under the new input.
    var activeMailReport: DNSMailReport? {
        guard let mailReport, let target = ToolTarget.parse(host),
            let resolverID = resolver?.id,
            mailRequest?.matches(host: target.host, type: .txt, resolverID: resolverID) == true
        else { return nil }
        return mailReport
    }

    /// The result scope the Copy button will copy right now.
    var copyScope: DNSResultScope? {
        switch tab {
        case .records:
            if activeComparison != nil { return .comparison }
            return activeResult == nil ? nil : .lookup
        case .mail:
            return activeMailReport == nil ? nil : .mailAuthentication
        case .reports:
            return activeMailReport == nil ? nil : .mailReport
        }
    }

    var copyDocument: DNSCopyDocument? {
        guard let scope = copyScope else { return nil }
        switch scope {
        case .lookup:
            guard let result = activeResult else { return nil }
            return DNSLookupCopy.document(
                host: result.host, type: resultRequest?.type ?? type,
                resolver: activeResolverLabel ?? result.resolver,
                milliseconds: result.milliseconds, records: result.records)
        case .comparison:
            return activeComparison?.copyDocument
        case .mailAuthentication, .mailReport:
            guard let report = activeMailReport else { return nil }
            return DNSMailCopy.document(report: report, scope: scope)
        case .propagation:
            return nil
        }
    }

    func run() {
        switch tab {
        case .records: runRecords()
        case .mail, .reports: runMail()
        }
    }

    private func runRecords() {
        guard !isRunning else { return }
        guard let target = ToolTarget.parse(host) else {
            errorMessage = String(localized: "Enter a domain name, for example example.com.")
            return
        }
        guard let selectedResolver = resolver else {
            errorMessage = String(localized: "Enter a resolver address, for example 1.1.1.1.")
            return
        }
        errorMessage = nil
        result = nil
        comparison = nil
        resultRequest = nil
        annotations = [:]
        notes = []
        enrichTask?.cancel()
        generation &+= 1
        let token = generation
        isRunning = true
        let selectedType = type
        let request = DNSRequestKey(
            host: target.host, type: selectedType, resolverID: selectedResolver.id)
        let lookupRunner = self.lookupRunner
        task = Task { [weak self] in
            guard let self else { return }
            let outcome: Result<DNSLookupResult, Error>
            do {
                outcome = .success(
                    try await lookupRunner(target.host, selectedType, selectedResolver))
            } catch {
                outcome = .failure(error)
            }
            guard !Task.isCancelled, token == self.generation else { return }
            switch outcome {
            case .success(let lookup):
                self.result = lookup
                self.resultRequest = request
                self.annotate(lookup, type: selectedType, resolver: selectedResolver)
            case .failure(let error):
                self.errorMessage = error.localizedDescription
            }
            self.isRunning = false
            self.task = nil
        }
    }

    /// Annotates the resolved addresses with country and network. Runs apart
    /// from the lookup so the table appears immediately.
    private func annotate(
        _ lookup: DNSLookupResult, type: DNSRecordType, resolver: DNSResolver
    ) {
        notes = []
        guard type == .a || type == .aaaa else { return }
        enrichTask?.cancel()
        let host = lookup.host
        enrichTask = Task { [weak self] in
            async let annotations = DNSAddressEnricher().annotations(for: lookup.records)
            async let systemRecords = Self.systemAnswer(
                host: host, type: type, askedResolver: resolver)
            let (filled, system) = await (annotations, systemRecords)
            guard let self, !Task.isCancelled else { return }
            self.annotations = filled
            self.notes = DNSAnswerExplanation.notes(
                records: lookup.records, systemRecords: system,
                organizations: filled.values.map(\.organization))
            self.enrichTask = nil
        }
    }

    /// Asks the system resolver the same question, unless that is what the
    /// user already used. A failure here is silence, not an error row: the
    /// answer above is still valid.
    private static func systemAnswer(
        host: String, type: DNSRecordType, askedResolver: DNSResolver
    ) async -> [DNSRecord]? {
        guard askedResolver.id != DNSResolver.system.id else { return nil }
        return try? await UDPDNSClient().lookup(
            host: host, type: type, resolver: .system, timeout: 3
        ).records
    }

    private func runMail() {
        guard !isRunning else { return }
        guard let target = ToolTarget.parse(host) else {
            errorMessage = String(localized: "Enter a domain name, for example example.com.")
            return
        }
        guard let selectedResolver = resolver else {
            errorMessage = String(localized: "Enter a resolver address, for example 1.1.1.1.")
            return
        }
        errorMessage = nil
        mailReport = nil
        mailRequest = nil
        generation &+= 1
        let token = generation
        isRunning = true
        let request = DNSRequestKey(
            host: target.host, type: .txt, resolverID: selectedResolver.id)
        let mailRunner = self.mailRunner
        task = Task { [weak self] in
            let report = await mailRunner(target.host, selectedResolver)
            guard let self else { return }
            guard !Task.isCancelled, token == self.generation else { return }
            self.mailReport = report
            self.mailRequest = request
            self.isRunning = false
            self.task = nil
        }
    }

    func clear() {
        generation &+= 1
        task?.cancel()
        task = nil
        enrichTask?.cancel()
        enrichTask = nil
        annotations = [:]
        notes = []
        comparisonTask?.cancel()
        comparisonTask = nil
        result = nil
        mailReport = nil
        comparison = nil
        errorMessage = nil
        isRunning = false
        isComparing = false
        resultRequest = nil
        mailRequest = nil
    }

    /// Sends the current name and type to every built-in resolver over UDP and
    /// DoH and reports whether the answers agree.
    func compare() {
        guard !isComparing else { return }
        guard let target = ToolTarget.parse(host) else {
            errorMessage = String(localized: "Enter a domain name, for example example.com.")
            return
        }
        errorMessage = nil
        comparison = nil
        result = nil
        resultRequest = nil
        generation &+= 1
        let token = generation
        isComparing = true
        let selectedType = type
        let comparisonRunner = self.comparisonRunner
        comparisonTask = Task { [weak self] in
            let report = await comparisonRunner(target.host, selectedType)
            guard let self else { return }
            guard !Task.isCancelled, token == self.generation else { return }
            self.comparison = report
            self.isComparing = false
            self.comparisonTask = nil
        }
    }
}
