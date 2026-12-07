import SwiftUI

/// Settings → Open source: what the shipped bundle redistributes and under
/// which licence.
///
/// The list comes from `OpenSourceLicenseCatalog`, so a component added to the
/// bundle without an entry here is a failing test rather than a missing page.
struct OpenSourceLicensesView: View {
    @State private var expanded: Set<String> = []

    var body: some View {
        Form {
            Section("Bundled with this build") {
                ForEach(OpenSourceLicenseCatalog.components) { component in
                    row(component)
                }
            }
            Section("Provided by macOS") {
                ForEach(OpenSourceLicenseCatalog.systemComponents) { component in
                    row(component)
                }
            }
        }
        .formStyle(.grouped)
        .padding(DesignToken.Spacing.large)
    }

    private func row(_ component: OpenSourceComponent) -> some View {
        DisclosureGroup(isExpanded: binding(for: component.id)) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                Text(component.notice)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let source = component.source {
                    Link(source.absoluteString, destination: source)
                        .font(.caption)
                }
                if let text = component.licenceText {
                    Text(text)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, DesignToken.Spacing.tight)
                }
            }
            .padding(.vertical, DesignToken.Spacing.tight)
        } label: {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text(component.name)
                    .font(Theme.Typography.cardTitle)
                Text("\(component.version) · \(component.licence)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { expanded.contains(id) },
            set: { isExpanded in
                if isExpanded {
                    expanded.insert(id)
                } else {
                    expanded.remove(id)
                }
            })
    }
}
