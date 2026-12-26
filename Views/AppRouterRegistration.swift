import SwiftUI

/// Hands SwiftUI's own `openWindow` action to `AppRouter`, so a menu-bar
/// click, global shortcut or deep link can open the main window after it was
/// closed. Mounted in the always-alive menu-bar scene and in the main window.
struct AppRouterRegistration: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onAppear {
                AppRouter.shared.registerOpenHandler {
                    openWindow(id: "main")
                }
            }
    }
}
