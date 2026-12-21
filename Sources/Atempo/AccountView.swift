import SwiftUI
import AtempoCore

@MainActor final class AccountSession: ObservableObject {
    @Published private(set) var account: DeviceAccount?
    @Published private(set) var snapshots: [DeviceMetrics] = []
    @Published private(set) var refreshed: Date?
    @Published private(set) var busy = false
    @Published private(set) var message: String?

    func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do { try await operation() }
            catch { message = error.localizedDescription }
        }
    }

    func connect(address: String, key: String, create: Bool) async throws {
        let defaults = UserDefaults.standard
        let installation = defaults.string(forKey: "syncInstallation").flatMap(UUID.init(uuidString:)) ?? UUID()
        let client = try DeviceAccount(address: address, key: key, installation: installation)
        try await client.signIn(create: create)
        defaults.set(installation.uuidString, forKey: "syncInstallation")
        account = client
    }

    func refresh(_ client: DeviceAccount) async throws {
        snapshots = try await client.snapshots()
        refreshed = Date()
    }

    func disconnect() {
        account = nil
        snapshots = []
        refreshed = nil
        message = nil
    }
}

struct AccountSection: View {
    @ObservedObject var session: AccountSession
    let capture: (DateInterval) throws -> DeviceMetrics
    #if os(macOS)
    @State private var address = "http://127.0.0.1:8743"
    #else
    @State private var address = ""
    #endif
    @State private var key = ""
    @State private var creating = false
    @State private var saved = false
    @State private var delete = false
    @State private var remove = false

    var body: some View {
        Section("Across devices") {
            Group {
                if let account = session.account {
                    connected(account)
                } else {
                    credentials
                }
            }.disabled(session.busy)
            if session.busy { ProgressView().controlSize(.small) }
            if let message = session.message {
                Label(message, systemImage: "exclamationmark.triangle").font(.callout)
            }
        }
    }

    @ViewBuilder private var credentials: some View {
        Text("An account is optional. Connect to your own Sielio Focus server to combine time across devices. Signing in shares no history.")
            .font(.callout).foregroundStyle(.secondary)
        TextField("Sync server", text: $address)
            .autocorrectionDisabled()
            #if os(iOS)
            .keyboardType(.URL).textInputAutocapitalization(.never)
            #endif
        if creating {
            Text("Save this private key in your password manager. Anyone with it can read or erase shared time. Lost keys can’t be recovered.")
            Text(key).font(.system(.callout, design: .monospaced)).textSelection(.enabled).privacySensitive()
            Toggle("I saved my key", isOn: $saved)
        } else {
            SecureField("Account key", text: $key)
        }
        HStack(spacing: 18) {
            Button(creating ? "Create account" : "Sign in") {
                session.run {
                    try await session.connect(address: address, key: key, create: creating)
                    key = ""
                    creating = false
                    saved = false
                }
            }.disabled(key.isEmpty || address.isEmpty || (creating && !saved))
            Button(creating ? "Cancel" : "Create an account…") {
                creating.toggle()
                saved = false
                key = creating ? DeviceAccount.newKey() : ""
            }
        }
        #if os(macOS)
        .buttonStyle(.bordered)
        #else
        .buttonStyle(.borderless)
        #endif
    }

    @ViewBuilder private func connected(_ account: DeviceAccount) -> some View {
        LabeledContent("Signed in until quit", value: account.server.absoluteString)
        Text("Sync replaces this device’s shared time with the last seven days. Only encrypted time intervals leave this device. App names and sites stay here. Refresh reads other devices without uploading.")
            .font(.callout).foregroundStyle(.secondary)
        HStack(spacing: 18) {
            Button("Sync last 7 days") {
                session.run {
                    let now = Date()
                    let metrics = try capture(DateInterval(start: now.addingTimeInterval(-604800), end: now))
                    try await account.publish(metrics)
                    try await session.refresh(account)
                }
            }
            Button("Refresh") { session.run { try await session.refresh(account) } }
            Button("Sign out") { session.disconnect() }
        }
        #if os(macOS)
        .buttonStyle(.bordered)
        #else
        .buttonStyle(.borderless)
        #endif
        SharedTotals(session: session)
        DisclosureGroup("Manage shared data") {
            Text("Signing out and deleting local history leave shared copies in place. Removing shared data keeps local history on every device.")
                .font(.callout).foregroundStyle(.secondary)
            Button("Remove this device’s copy…", role: .destructive) { remove = true }
                .confirmationDialog("Remove this device’s shared time?", isPresented: $remove) {
                    Button("Remove shared copy", role: .destructive) {
                        session.run { try await account.removeDevice(); try await session.refresh(account) }
                    }
                }
            Button("Delete account…", role: .destructive) { delete = true }
                .confirmationDialog("Delete the account and shared time from all devices?", isPresented: $delete) {
                    Button("Delete account", role: .destructive) {
                        session.run { try await account.deleteAccount(); session.disconnect() }
                    }
                }
        }
    }
}

struct SharedTotals: View {
    @ObservedObject var session: AccountSession
    var body: some View {
        if let end = session.refreshed {
            let range = DateInterval(start: end.addingTimeInterval(-604800), end: end)
            let metrics = DeviceMetrics.combined(session.snapshots, in: range)
            VStack(alignment: .leading, spacing: 8) {
                Text(session.snapshots.count == 1 ? "Last 7 days · 1 device" : "Last 7 days · \(session.snapshots.count) devices").font(.headline)
                LabeledContent("Focus timer", value: duration(metrics.focusSeconds))
                LabeledContent("Computer activity", value: duration(metrics.activeSeconds))
                Text("Read \(end.formatted(date: .abbreviated, time: .shortened)). Overlaps count once. Timer time includes time away from the screen.")
                    .font(.caption).foregroundStyle(.secondary)
            }.monospacedDigit()
        }
    }

    private func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }
}
