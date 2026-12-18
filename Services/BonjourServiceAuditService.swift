import Foundation
import Network

/// Browses the declared Bonjour service types for a short window and returns a
/// snapshot. It resolves no addresses and makes no connection attempts.
enum BonjourServiceAuditService {
    private static let policyDeniedCode: Int32 = -65570

    static func run(timeout: TimeInterval = 2.5) async -> BonjourServiceAuditReport {
        await withCheckedContinuation { continuation in
            let queue = DispatchQueue(label: "LanFi.BonjourServiceAudit")
            queue.async {
                var browsers: [NWBrowser] = []
                var byType: [String: [String: BonjourServiceObservation]] = [:]
                var failedTypes: [String: String] = [:]
                var denied = false
                var finished = false

                func finish() {
                    guard !finished else { return }
                    finished = true
                    for browser in browsers {
                        browser.stateUpdateHandler = nil
                        browser.browseResultsChangedHandler = nil
                        browser.cancel()
                    }
                    let services = byType.values.flatMap { $0.values }.sorted { lhs, rhs in
                        if lhs.type != rhs.type { return lhs.type < rhs.type }
                        return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                    }
                    let status: BonjourServiceAuditAnalyzer.Status
                    if denied {
                        status = .policyDenied
                    } else if failedTypes.count == BonjourServiceCatalog.types.count,
                        let first = failedTypes.values.sorted().first
                    {
                        status = .failed(first)
                    } else {
                        status = .ok
                    }
                    let report = BonjourServiceAuditAnalyzer.report(
                        services: services, duration: timeout, status: status, at: Date())
                    continuation.resume(returning: report)
                }

                for type in BonjourServiceCatalog.types {
                    // `local.` keeps the query on the local link and avoids
                    // wide-area NoAuth failures from the search domains.
                    let browser = NWBrowser(
                        for: .bonjourWithTXTRecord(type: type, domain: "local."),
                        using: NWParameters())
                    browser.stateUpdateHandler = { state in
                        switch state {
                        case .waiting(let error):
                            // Waiting is not fatal. A PolicyDenied error means
                            // local network access is missing; discard stale
                            // results so a dead browser is not read as an empty LAN.
                            if case .dns(let code) = error, Int32(code) == policyDeniedCode {
                                denied = true
                                byType[type] = [:]
                            }
                        case .failed(let error):
                            if case .dns(let code) = error, Int32(code) == policyDeniedCode {
                                denied = true
                            } else {
                                failedTypes[type] = error.localizedDescription
                            }
                            byType[type] = [:]
                        case .cancelled:
                            byType[type] = [:]
                        default:
                            break
                        }
                    }
                    browser.browseResultsChangedHandler = { results, _ in
                        var current: [String: BonjourServiceObservation] = [:]
                        for result in results {
                            guard
                                case .service(let name, let serviceType, let domain, _) =
                                    result.endpoint
                            else { continue }
                            let normalizedType =
                                serviceType.hasSuffix(".")
                                ? String(serviceType.dropLast()) : serviceType
                            let interfaces = result.interfaces.map(\.name).sorted()
                            var txt: [String: String] = [:]
                            if case .bonjour(let record) = result.metadata {
                                txt = record.dictionary ?? [:]
                            }
                            let observation = BonjourServiceObservation(
                                name: name, type: normalizedType,
                                domain: domain.isEmpty ? nil : domain, interfaces: interfaces,
                                txt: txt)
                            if let existing = current[observation.id] {
                                current[observation.id] = BonjourServiceObservation(
                                    name: existing.name, type: existing.type,
                                    domain: existing.domain,
                                    interfaces: Array(
                                        Set(existing.interfaces).union(interfaces)
                                    ).sorted(),
                                    txt: txt.isEmpty ? existing.txt : txt)
                            } else {
                                current[observation.id] = observation
                            }
                        }
                        byType[type] = current
                    }
                    browsers.append(browser)
                    browser.start(queue: queue)
                }
                queue.asyncAfter(deadline: .now() + max(0.5, timeout)) {
                    finish()
                }
            }
        }
    }
}
