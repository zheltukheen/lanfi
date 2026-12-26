import Foundation

/// Workspace-local sheet and inspector triggers. Cross-screen navigation goes
/// through `AppRouter` instead of a notification, so a closed window still
/// receives the destination (D02).
extension Notification.Name {
    static let lanfiShowWiFiTool = Notification.Name("LanFi.showWiFiTool")
    static let lanfiShowInspector = Notification.Name("LanFi.showInspector")
    static let lanfiSelectShelfDevice = Notification.Name("LanFi.selectShelfDevice")
}
