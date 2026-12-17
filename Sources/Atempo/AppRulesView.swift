import SwiftUI
import AppKit
import UniformTypeIdentifiers
import AtempoCore

struct AppRulesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var search = ""
    @State private var website = ""
    @State private var category: ActivityCategory = .work
    @State private var validationError: String?

    var body: some View {
        Section {
            TextField("Search apps & websites", text: $search)
            Text("Choose a category or exclude an item directly. Changes also apply to historical reports.")
                .font(.caption).foregroundStyle(AtempoTheme.muted)
        }
        Section("Apps") {
            let apps = model.knownApps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search) }
            if apps.isEmpty { Text("No matching apps. Add one or enable tracking.").foregroundStyle(AtempoTheme.muted) }
            ForEach(apps) { app in TrackingRuleRow(kind: .app, value: app.id, name: app.name) }
            Button("Add app…", action: chooseApp)
        }
        Section("Websites") {
            ForEach(model.preferences.rules.filter { $0.kind == .domain && (search.isEmpty || $0.value.localizedCaseInsensitiveContains(search)) }) { rule in
                TrackingRuleRow(kind: .domain, value: rule.value, name: rule.value)
            }
            HStack {
                TextField("Hostname, e.g. github.com", text: $website).onSubmit(addWebsite)
                Picker("Category for new website", selection: $category) {
                    ForEach(ActivityCategory.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().frame(width: 135)
                Button("Add", action: addWebsite).disabled(website.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let validationError { Text(validationError).font(.caption).foregroundStyle(.red) }
            Text("Website categories override browser categories. Excluded apps and websites are hidden from reports and exports.")
                .font(.caption).foregroundStyle(AtempoTheme.muted)
        }
    }
    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]; panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false; panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add app"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        if !model.preferences.rules.contains(where: { $0.kind == .app && $0.value == id.lowercased() }) {
            model.setRule(kind: .app, value: id, category: .uncategorized, excluded: false)
        }
    }
    private func addWebsite() {
        let raw = website.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !raw.contains("/"), !raw.contains(" "), let host = ActivityIdentity.hostname(from: "https://" + raw), host.contains(".") else {
            validationError = "Enter a hostname without a URL scheme or path."; return
        }
        let excluded = model.preferences.rules.last { $0.kind == .domain && $0.value == host }?.excluded ?? false
        if model.setRule(kind: .domain, value: host, category: category, excluded: excluded) { website = ""; validationError = nil }
    }
}

private struct TrackingRuleRow: View {
    @EnvironmentObject private var model: AppModel
    var kind: TrackingRule.Kind
    var value: String
    var name: String
    private var rule: TrackingRule? { model.preferences.rules.last { $0.kind == kind && $0.value == value.lowercased() } }
    var body: some View {
        HStack(spacing: 12) {
            if kind == .app { AppIdentityView(bundleID: value, name: name) }
            else { Label(name, systemImage: "globe").lineLimit(1).help(name) }
            Spacer(minLength: 4)
            Picker("Category for \(name)", selection: Binding(get: { rule?.category ?? .uncategorized }, set: { category in
                model.setRule(kind: kind, value: value, category: category, excluded: rule?.excluded ?? false)
            })) {
                ForEach(ActivityCategory.allCases) { category in Text(category.rawValue).tag(category) }
            }.labelsHidden().frame(width: 135)
            Toggle("Exclude", isOn: Binding(get: { rule?.excluded ?? false }, set: { excluded in
                model.setRule(kind: kind, value: value, category: rule?.category ?? .uncategorized, excluded: excluded)
            })).toggleStyle(.checkbox).accessibilityLabel("Exclude \(name)")
            if kind == .domain {
                Button {
                    model.changePreferences { $0.rules.removeAll { $0.kind == kind && $0.value == value.lowercased() } }
                } label: { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel("Remove rule for \(name)")
            }
        }
    }
}
