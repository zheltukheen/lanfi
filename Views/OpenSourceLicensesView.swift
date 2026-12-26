import SwiftUI

/// Settings → Open source: what the shipped bundle redistributes and under
/// which licence.
///
/// The list comes from `OpenSourceLicenseCatalog`, so a component added to the
/// bundle without an entry here is a failing test rather than a missing page.
struct OpenSourceLicensesView: View {
    @State private var expanded: Set<String> = []
    @State private var query = ""

    private var bundled: [OpenSourceComponent] {
        filter(OpenSourceLicenseCatalog.components)
    }

    private var system: [OpenSourceComponent] {
        filter(OpenSourceLicenseCatalog.systemComponents)
    }

    var body: some View {
        Form {
            Section {
                TextField("Search licenses", text: $query)
                    .textFieldStyle(.roundedBorder)
            }
            if !bundled.isEmpty {
                Section("Bundled with this build") {
                    ForEach(bundled) { component in
                        row(component)
                    }
                }
            }
            if !system.isEmpty {
                Section("Provided by macOS") {
                    ForEach(system) { component in
                        row(component)
                    }
                }
            }
            if bundled.isEmpty && system.isEmpty {
                Section {
                    Text(
                        String(
                            format: String(localized: "No component matches “%@”."), query)
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .padding(DesignToken.Spacing.large)
    }

    /// Search runs on the bundled catalogue, so looking up a licence never
    /// makes a request.
    private func filter(_ components: [OpenSourceComponent]) -> [OpenSourceComponent] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return components }
        return components.filter { component in
            component.name.localizedCaseInsensitiveContains(trimmed)
                || component.licence.localizedCaseInsensitiveContains(trimmed)
                || component.notice.localizedCaseInsensitiveContains(trimmed)
        }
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
