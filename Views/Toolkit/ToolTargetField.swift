import LanFiCore
import Foundation
import SwiftUI

/// Host/domain field shared by every probe screen, with a history menu.
struct ToolTargetField: View {
    @ObservedObject private var target = AnalysisTarget.shared
    @Binding var text: String
    var placeholder: String = "Host or IP address"
    var maxWidth: CGFloat = 280
    var isRunning: Bool = false
    var onSubmit: () -> Void = {}

    var body: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            TextField(placeholder, text: binding)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: maxWidth)
                .onSubmit {
                    onSubmit()
                }
            Menu {
                if target.history.isEmpty {
                    Text("No recent addresses")
                } else {
                    ForEach(target.history, id: \.self) { item in
                        Button(item) {
                            text = item
                        }
                    }
                    Divider()
                    Button("Clear history") { clearHistory() }
                }
            } label: {
                // A visible label, not just a glyph: the history is only useful
                // if it is discoverable next to the field.
                AppMenuLabel(
                    title: String(localized: "Recent"),
                    systemImage: "clock.arrow.circlepath",
                    showsChevron: false)
            }
            .appMenuStyle()
            .help("Recent addresses")
            .accessibilityLabel("Recent addresses")
        }
        .onAppear {
            guard !isRunning else { return }
            if !target.value.isEmpty, target.value != text { text = target.value }
        }
        .onChange(of: target.value) { value in
            guard !isRunning else { return }
            if !value.isEmpty, value != text { text = value }
        }
    }

    private var binding: Binding<String> {
        Binding(
            get: { text },
            set: { newValue in
                text = newValue
                // Live propagation: switching tools keeps the half-typed host.
                target.adopt(newValue)
            })
    }

    private func clearHistory() {
        target.clearHistory()
    }
}
