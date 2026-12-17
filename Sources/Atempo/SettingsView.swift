import SwiftUI
import AppKit
import AtempoCore

enum SettingsPane: String, CaseIterable, Identifiable {
    case focus = "Focus", appearance = "Appearance", tracking = "Tracking", apps = "Apps & sites", data = "Data"
    var id: String { rawValue }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var deleteAll = false
    @State private var deleteStart = Date()
    @State private var deleteEnd = Date()
    @State private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            Picker("Settings section", selection: $model.settingsPane) {
                ForEach(SettingsPane.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 32).padding(.vertical, 20)
            Form {
                switch model.settingsPane {
                case .focus: focusSettings
                case .appearance: appearanceSettings
                case .tracking: trackingSettings
                case .apps: AppRulesView()
                case .data: dataSettings
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
        }.background(AtempoTheme.paper)
        .confirmationDialog("Delete \(deleteAll ? "all history" : "selected history")?", isPresented: $confirmDelete) {
            Button("Delete history", role: .destructive) {
                let start = Calendar.current.startOfDay(for: deleteStart)
                let end = MetricsAggregator.day(containing: max(deleteEnd, deleteStart)).end
                model.deleteHistory(in: deleteAll ? nil : DateInterval(start: start, end: end))
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone. The current timer ends; sessions overlapping the selected dates are removed as a whole. Export first to keep a copy.")
        }
    }

    @ViewBuilder private var appearanceSettings: some View {
        Section("Theme") {
            Picker("Appearance", selection: preference(\.appearance)) {
                ForEach(Appearance.allCases, id: \.self) { mode in
                    Text(mode.rawValue.capitalized).tag(mode)
                }
            }.pickerStyle(.segmented)
        }
        Section("Menu bar") {
            Toggle("Show Atempo in the Dock", isOn: preference(\.showInDock))
            Text("With the Dock icon hidden, open Atempo from the sunrise in the menu bar.")
                .font(.caption).foregroundStyle(AtempoTheme.muted)
        }
        Section("Desktop widget") {
            Picker("Timer size", selection: preference(\.desktopWidget)) {
                ForEach(DesktopWidgetSize.allCases, id: \.self) { size in
                    Text(size.rawValue.capitalized).tag(size)
                }
            }.pickerStyle(.segmented)
            Text("Drag the timer on your desktop to move it. It stays visible on the desktop while Atempo is open.")
                .font(.caption).foregroundStyle(AtempoTheme.muted)
        }
    }

    @ViewBuilder private var focusSettings: some View {
        Section("Profiles") { ProfileSettingsView() }
        Section("Custom timer") {
            durationStepper("Focus", keyPath: \.focus, range: 1...120)
            durationStepper("Short break", keyPath: \.shortBreak, range: 1...60)
            durationStepper("Long break", keyPath: \.longBreak, range: 1...120)
            Text("Used when Custom is selected. New sessions start manually; every fourth focus is followed by a long break.")
                .font(.caption).foregroundStyle(AtempoTheme.muted)
        }
        Section("Sound & notifications") {
            Toggle("Completion sound", isOn: preference(\.soundEnabled))
            HStack {
                Text(model.notificationStatus).foregroundStyle(AtempoTheme.muted)
                Spacer()
                Button("Enable notifications") { model.requestNotifications() }.disabled(model.preview)
            }
        }
    }

    @ViewBuilder private var trackingSettings: some View {
        Section("Activity") {
            Toggle("Track app activity", isOn: preference(\.trackingEnabled)).disabled(model.preview)
            Stepper("Idle after \(model.preferences.idleMinutes) minutes", value: Binding(
                get: { model.preferences.idleMinutes }, set: { value in model.changePreferences { $0.idleMinutes = value } }), in: 1...30)
            Text("Idle time, sleep, and time away from this Mac are excluded.").font(.caption).foregroundStyle(AtempoTheme.muted)
        }
        Section("Website details") {
            ForEach(SupportedBrowser.allCases) { browser in
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(isOn: Binding(get: { model.preferences.enabledBrowsers.contains(browser.rawValue) },
                        set: { model.enableBrowser(browser, enabled: $0) })) {
                        AppIdentityView(bundleID: browser.rawValue, name: browser.name)
                    }.disabled(model.preview)
                    if model.preferences.enabledBrowsers.contains(browser.rawValue) {
                        HStack {
                            Text(model.browserStatus[browser.rawValue] ?? "Open the browser to grant access")
                                .font(.caption).foregroundStyle(AtempoTheme.muted)
                            Spacer()
                            Button("Retry") { model.retryBrowser(browser) }.controlSize(.small)
                        }
                    }
                }
            }
            Text("Open an enabled browser to grant Automation access. Only hostnames are saved. Private windows are not always detected; pause tracking for private activity.")
                .font(.caption).foregroundStyle(AtempoTheme.muted)
            Button("Automation settings…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(url) }
            }
        }
        Section("Startup") {
            Toggle("Launch at login", isOn: Binding(get: { model.loginEnabled }, set: model.setLaunchAtLogin)).disabled(model.preview)
            Text("Closing the window keeps the menu bar running. Quit Atempo to stop tracking.").font(.caption).foregroundStyle(AtempoTheme.muted)
        }
    }

    @ViewBuilder private var dataSettings: some View {
        AccountSection(session: model.devices, capture: model.sharedSnapshot).disabled(model.preview)
        Section("Local history") {
            Label("Stored on this Mac", systemImage: "internaldrive")
            Text("App and site history stays on this Mac. Deleting local history leaves previously shared snapshots in your account.")
                .font(.caption).foregroundStyle(AtempoTheme.muted)
            Button("Export CSV…") { model.exportHistory() }.disabled(model.storageFailed)
        }
        Section {
            DisclosureGroup("Delete history…") {
                Toggle("All history", isOn: $deleteAll)
                if !deleteAll {
                    DatePicker("From", selection: $deleteStart, displayedComponents: .date)
                    DatePicker("Through", selection: $deleteEnd, in: deleteStart..., displayedComponents: .date)
                }
                Button("Delete history…", role: .destructive) { confirmDelete = true }.disabled(model.preview || model.storageFailed)
            }
        }
        Section { Text("Atempo 0.1.0 · GPL-3.0 · macOS 14+").font(.caption).foregroundStyle(AtempoTheme.muted) }
    }

    private func preference<Value>(_ path: WritableKeyPath<Preferences, Value>) -> Binding<Value> {
        Binding(get: { model.preferences[keyPath: path] }, set: { value in model.changePreferences { $0[keyPath: path] = value } })
    }
    private func durationStepper(_ label: String, keyPath: WritableKeyPath<TimerConfiguration, TimeInterval>, range: ClosedRange<Int>) -> some View {
        Stepper("\(label): \(Int(model.preferences.timer[keyPath: keyPath] / 60)) min", value: Binding(
            get: { Int(model.preferences.timer[keyPath: keyPath] / 60) }, set: { value in model.changePreferences { $0.timer[keyPath: keyPath] = Double(value * 60) } }), in: range)
    }
}

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            AtempoMark().foregroundStyle(AtempoTheme.accent).frame(width: 54, height: 34)
            Text("Welcome to Atempo").font(AtempoTheme.heading(35)).tracking(-0.5)
            Text("Choose how you’d like to spend your time. You can change this later in Settings.").font(.title3).foregroundStyle(AtempoTheme.muted)
            VStack(alignment: .leading, spacing: 16) {
                Label("App names and websites stay on this Mac", systemImage: "lock")
                Label("Idle time and time away are excluded", systemImage: "moon")
                Label("Website tracking is optional, per browser", systemImage: "globe")
            }
            Text("Atempo records app names, website hostnames, and time intervals. It does not capture screenshots, typing, page content, or full URLs. Browser tracking can be enabled in Settings.")
                .foregroundStyle(AtempoTheme.muted)
            HStack {
                Button("Use timer only") { model.changePreferences { $0.onboardingCompleted = true }; model.showOnboarding = false }
                Spacer()
                Button("Start with app tracking") { model.finishOnboarding() }.buttonStyle(BrandedActionStyle())
            }
        }.padding(40).frame(width: 540).background(AtempoTheme.paper).foregroundStyle(AtempoTheme.ink)
    }
}
