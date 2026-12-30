import Foundation

/// Drives the opt-in "use this resolver" flow on the DNS screen. Nothing is
/// applied until `apply()` runs from the confirmation sheet, and every call
/// shows the current and the pending servers first. A result is only ever read
/// back from the system, never inferred from the plan or from a benchmark.
@MainActor
final class DNSResolverSwitchModel: ObservableObject {
    @Published private(set) var services: [String] = []
    @Published var selectedService = ""
    @Published private(set) var currentServers: [String] = []
    @Published private(set) var backup: DNSResolverBackup?
    @Published private(set) var isWorking = false
    @Published private(set) var message: String?
    @Published var errorMessage: String?
    /// Non-nil while the confirmation sheet is open.
    @Published var pendingPlan: DNSResolverPlan?
    @Published var pendingApply = false
    @Published private(set) var stage: DNSResolverSwitchStage = .idle

    private let service: any DNSResolverSwitching
    private var loadID = 0

    init(service: any DNSResolverSwitching = DNSResolverSwitchService()) {
        self.service = service
    }

    var currentLabel: String {
        currentServers.isEmpty
            ? String(localized: "Automatic (DHCP)")
            : currentServers.joined(separator: ", ")
    }

    func load() async {
        guard !isWorking else { return }
        loadID += 1
        let token = loadID
        isWorking = true
        defer { if token == loadID { isWorking = false } }
        do {
            let names = try await service.services()
            guard token == loadID else { return }
            services = names
            if !services.contains(selectedService) {
                selectedService = services.first ?? ""
            }
            backup = service.backup()
            if !selectedService.isEmpty {
                let servers = try await service.currentServers(service: selectedService)
                guard token == loadID else { return }
                currentServers = servers
            }
            errorMessage = nil
        } catch {
            guard token == loadID else { return }
            errorMessage = error.localizedDescription
        }
    }

    func selectService(_ name: String) async {
        guard !pendingApply else { return }
        pendingPlan = nil
        stage = .idle
        message = nil
        errorMessage = nil
        loadID += 1
        let token = loadID
        isWorking = true
        defer { if token == loadID { isWorking = false } }
        do {
            let servers = try await service.currentServers(service: name)
            guard token == loadID else { return }
            selectedService = name
            currentServers = servers
            errorMessage = nil
        } catch {
            guard token == loadID else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Opens the confirmation sheet; no authorization is requested here.
    func prepare(servers: [String], name: String) {
        guard !isWorking else { return }
        errorMessage = nil
        message = nil
        restoring = false
        if let problem = DNSResolverSwitch.validate(servers) {
            errorMessage = problem
            return
        }
        guard !selectedService.isEmpty else {
            errorMessage = String(localized: "Choose a network service first.")
            return
        }
        let plan = DNSResolverPlan(
            service: selectedService, currentServers: currentServers,
            newServers: servers, resolverName: name)
        pendingPlan = plan
        stage = .preview(plan)
    }

    private var restoring = false

    func prepareRevert() async {
        guard !isWorking else { return }
        errorMessage = nil
        message = nil
        guard let backup else {
            errorMessage = String(
                localized: "LanFi has not changed DNS on this Mac, so there is nothing to revert.")
            return
        }
        await selectService(backup.service)
        guard !isWorking, errorMessage == nil, selectedService == backup.service else { return }
        restoring = true
        let plan = DNSResolverPlan(
            service: backup.service,
            currentServers: currentServers,
            newServers: backup.servers,
            resolverName: String(localized: "the previous setting"))
        pendingPlan = plan
        stage = .preview(plan)
    }

    /// Closes the confirmation sheet without asking for authorization.
    func cancel() {
        guard pendingPlan != nil else { return }
        pendingPlan = nil
        message = nil
        errorMessage = nil
        stage = .cancelled
    }

    func apply() async {
        guard let plan = pendingPlan, !pendingApply else { return }
        if restoring {
            await revert()
            return
        }
        if plan.isNoOp {
            pendingPlan = nil
            stage = .noChange(plan)
            message = String(
                format: String(localized: "DNS already uses %@ on %@."),
                plan.resolverName, plan.service)
            errorMessage = nil
            return
        }
        pendingApply = true
        isWorking = true
        stage = .applying(plan)
        defer {
            pendingApply = false
            isWorking = false
        }
        do {
            try await service.apply(plan)
            pendingPlan = nil
            stage = .applied(plan)
            message =
                plan.isRevertToAutomatic
                ? String(localized: "DNS is back on DHCP.")
                : String(
                    format: String(localized: "DNS switched to %@ on %@."),
                    plan.resolverName, plan.service)
            backup = service.backup()
            errorMessage = nil
            await readBack(service: plan.service)
        } catch let error as DNSResolverSwitchService.SwitchError
            where error == .authorizationCancelled
        {
            pendingPlan = nil
            stage = .cancelled
            message = nil
            errorMessage = error.localizedDescription
        } catch {
            pendingPlan = nil
            stage = .failed(error.localizedDescription)
            message = nil
            errorMessage = error.localizedDescription
        }
    }

    func revert() async {
        guard !isWorking else { return }
        isWorking = true
        pendingApply = true
        if let plan = pendingPlan { stage = .applying(plan) }
        defer {
            pendingPlan = nil
            pendingApply = false
            isWorking = false
        }
        do {
            let plan = try await service.revert()
            pendingPlan = nil
            stage = .applied(plan)
            message = String(
                format: String(localized: "DNS restored on %@."), plan.service)
            backup = service.backup()
            selectedService = plan.service
            errorMessage = nil
            await readBack(service: plan.service)
        } catch let error as DNSResolverSwitchService.SwitchError
            where error == .authorizationCancelled
        {
            pendingPlan = nil
            stage = .cancelled
            message = nil
            errorMessage = error.localizedDescription
        } catch {
            stage = .failed(error.localizedDescription)
            message = nil
            errorMessage = error.localizedDescription
        }
    }

    /// Reads the servers back from the system after a change. A failed read
    /// keeps the previous list and reports the failure; it never fills in the
    /// planned servers as if they had been confirmed.
    private func readBack(service name: String) async {
        do {
            currentServers = try await service.currentServers(service: name)
        } catch {
            errorMessage = String(
                localized: "The DNS change completed, but the current servers could not be read back."
            )
        }
    }
}
