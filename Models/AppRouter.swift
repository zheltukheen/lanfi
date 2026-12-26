import AppKit
import Foundation

/// One screen destination inside the main window. Every entry point — menu
/// bar, ⌘K palette, menu commands, global shortcut, deep link and in-app
/// buttons — builds this value and hands it to `AppRouter`.
enum AppDestination: Equatable, Sendable {
    case tool(ToolboxTool, subroute: String? = nil)
    case wifiPanel(Int)
    case search(String)
    case runDiagnostics
    case settings(SettingsSection)
    case device(String)
    case commandPalette

    /// An unavailable tool or a retired panel falls back to a safe parent
    /// screen instead of leaving the workspace blank.
    func resolved() -> AppDestination {
        switch self {
        case .tool(let tool, let subroute):
            if tool.isAvailable { return .tool(tool, subroute: subroute) }
            let host = tool.sidebarHost
            if host != tool, host.isAvailable { return .tool(host, subroute: subroute) }
            return .tool(.overview)
        case .wifiPanel(let tab):
            guard WiFiPanel(rawValue: tab) != nil else {
                return .wifiPanel(WiFiPanel.overview.rawValue)
            }
            return self
        default:
            return self
        }
    }
}

/// The single owner of in-window navigation (D02).
///
/// A request may arrive before the main view is mounted (menu bar with the
/// window closed, a deep link at launch, two quick commands), so it waits in
/// `pending` and the first mounted view consumes it. `open` also brings the
/// main window forward through a handler registered by a live SwiftUI scene.
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    @Published private(set) var pending: AppDestination?

    private var openMainWindow: (@MainActor () -> Void)?

    func registerOpenHandler(_ handler: @escaping @MainActor () -> Void) {
        openMainWindow = handler
    }

    /// Records the destination without touching a window. Latest request wins;
    /// tests and the view drive this path.
    func request(_ destination: AppDestination) {
        pending = destination
    }

    /// Returns the pending destination once and clears it.
    func takePending() -> AppDestination? {
        defer { pending = nil }
        return pending
    }

    /// Requests a destination and brings its window forward. Settings keeps
    /// its own router because it owns a separate window.
    func open(_ destination: AppDestination) {
        if case .settings(let section) = destination {
            SettingsRouter.shared.open(section)
            return
        }
        request(destination)
        // `NSApp` is nil in a plain unit-test bundle; the route still queues
        // and the registered window handler still runs.
        if let application = NSApp {
            application.activate(ignoringOtherApps: true)
        }
        if let openMainWindow {
            openMainWindow()
        } else if let application = NSApp,
            let window = application.windows.first(where: { $0.canBecomeMain })
        {
            window.makeKeyAndOrderFront(nil)
        }
    }

    /// Deep links and menu entries share one mapping so they cannot drift.
    static func destination(for link: DeepLink) -> AppDestination {
        switch link {
        case .tab(let index):
            switch index {
            case 2: return .tool(.networkMonitor)
            case 6: return .tool(.internetCheck)
            default: return .wifiPanel(index)
            }
        case .interfaces:
            return .tool(.networkMonitor)
        case .search(let query):
            return .search(query)
        case .runDiagnostics:
            return .runDiagnostics
        case .toolkit(let tool):
            return .tool(tool, subroute: nil)
        case .device(let tag):
            return .device(tag)
        }
    }
}
