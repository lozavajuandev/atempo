import SwiftUI
import AtempoCore

@MainActor final class AccountSession: ObservableObject {
    typealias Capture = (DateInterval) throws -> DeviceMetrics

    @Published private(set) var account: DeviceAccount?
    @Published private(set) var snapshots: [String: DeviceMetrics] = [:]
    @Published private(set) var refreshed: Date?
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    /// The person asked this device to share its time and stay signed in.
    @Published private(set) var automatic = false

    /// Disposable copies and previews never touch the keychain.
    private let remembers: Bool
    private var credentials: AccountCredentials?
    private var current: Task<Void, Never>?
    private var syncing = false
    private var attempted: Date?
    private static let automaticKey = "syncAutomatic"

    init(remembers: Bool) {
        self.remembers = remembers
        guard remembers, UserDefaults.standard.bool(forKey: Self.automaticKey) else { return }
        Task {
            // macOS can ask for permission here after an update. Keep that wait off the main thread.
            let saved = await Task.detached { Result { try AccountCredentials.load() } }.value
            guard account == nil else { return }
            do {
                guard let saved = try saved.get() else { throw AccountError.vault }
                account = try client(saved)
                credentials = saved
                automatic = true
            } catch { message = AccountError.vault.localizedDescription }
        }
    }

    /// Time from the account's other devices. This one always reads its own history instead.
    var others: [DeviceMetrics] {
        snapshots.filter { $0.key != account?.device }.map(\.value)
    }
    var sharedGoal: DailyGoal? { automatic ? DailyGoal.latest(others.compactMap(\.goal)) : nil }

    /// One request at a time. A tap waits for a background sync instead of getting lost.
    func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        message = nil
        enqueue(operation) { self.busy = false }
    }

    private func enqueue(_ operation: @escaping @MainActor () async throws -> Void, then finish: @escaping @MainActor () -> Void) {
        let previous = current
        current = Task {
            await previous?.value
            let before = message
            do {
                try await operation()
                // An earlier problem is over. Something this one had to say stays.
                if message == before { message = nil }
            } catch { message = error.localizedDescription }
            finish()
        }
    }

    private func client(_ credentials: AccountCredentials) throws -> DeviceAccount {
        let defaults = UserDefaults.standard
        let installation = defaults.string(forKey: "syncInstallation").flatMap(UUID.init(uuidString:)) ?? UUID()
        defaults.set(installation.uuidString, forKey: "syncInstallation")
        return try DeviceAccount(address: credentials.address, key: credentials.key, installation: installation)
    }

    func connect(address: String, key: String, create: Bool) async throws {
        let entered = AccountCredentials(address: address, key: key)
        let client = try client(entered)
        try await client.signIn(create: create)
        account = client
        credentials = entered
    }

    func refresh() async throws {
        guard let client = account else { return }
        receive(try await client.snapshots(), from: client)
    }

    private func receive(_ latest: [String: DeviceMetrics], from client: DeviceAccount) {
        // Signing out while the request was on its way discards the answer.
        guard account?.device == client.device else { return }
        snapshots = latest
        refreshed = Date()
    }

    func sync(_ capture: Capture) async throws {
        guard let client = account else { return }
        let now = Date()
        receive(try await client.publish(capture(DateInterval(start: now.addingTimeInterval(-604800), end: now))), from: client)
    }

    /// Safe to call often. It only reaches the server when sharing is on and the last attempt is old enough.
    func keepInSync(every interval: TimeInterval, _ capture: @escaping Capture) {
        guard automatic, !syncing, !busy, attempted.map({ Date().timeIntervalSince($0) >= interval }) ?? true else { return }
        attempted = Date()
        syncing = true
        enqueue({ if self.automatic { try await self.sync(capture) } }, then: { self.syncing = false })
    }
    /// Something other devices care about just changed.
    func syncSoon() { attempted = nil }

    func setAutomatic(_ enabled: Bool) {
        guard enabled != automatic else { return }
        if remembers {
            do {
                if enabled, let credentials { try credentials.save() } else { try AccountCredentials.clear() }
            } catch {
                message = error.localizedDescription
                // Turning it off never depends on the keychain.
                if enabled { return }
            }
            UserDefaults.standard.set(enabled, forKey: Self.automaticKey)
        }
        automatic = enabled
        syncSoon()
    }

    func removeCopy() async throws {
        setAutomatic(false)
        try await account?.removeDevice()
        try await refresh()
    }

    func disconnect() {
        message = nil
        setAutomatic(false)
        account = nil
        credentials = nil
        snapshots = [:]
        refreshed = nil
    }

    #if ATEMPO_DEV
    /// Pretend the Mac app finished a session today. Nothing leaves the disposable copy.
    func rehearse(minutes: Int) {
        let now = Date()
        let day = DateInterval(start: Calendar.current.startOfDay(for: now), end: now)
        let start = now.addingTimeInterval(-Double(minutes * 60))
        let session = FocusSession(kind: .focus, startedAt: start, plannedDuration: Double(minutes * 60),
                                   segments: [TimeSpan(start: start, end: now)])
        snapshots["rehearsal"] = DeviceMetrics(activity: [], sessions: [session], rules: [], range: day, platform: "mac")
        refreshed = now
    }
    #endif
}

struct AccountSection: View {
    @ObservedObject var session: AccountSession
    let capture: AccountSession.Capture
    @State private var address = DeviceAccount.defaultServer
    @State private var key = ""
    @State private var creating = false
    @State private var saved = false
    @State private var delete = false
    @State private var remove = false

    private var title: String {
        #if os(macOS)
        return rhythmText("Sumar mis dispositivos", "Add up my devices")
        #else
        // The page already carries that name.
        return rhythmText("iPhone y Mac", "iPhone and Mac")
        #endif
    }

    var body: some View {
        Section(title) {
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
        Text(rhythmText("Suma el foco de tu iPhone y tu Mac con una clave privada, la misma en ambos. Es opcional y conectarla no comparte nada todavía.",
                        "Add up focus from your iPhone and Mac with a private key, the same on both. It’s optional, and connecting shares nothing yet."))
            .font(.callout).foregroundStyle(.secondary)
        if creating {
            Text(rhythmText("Guarda esta clave en tu gestor de contraseñas. Quien la tenga puede leer o borrar el tiempo compartido. No se puede recuperar.",
                            "Save this private key in your password manager. Anyone with it can read or erase shared time. Lost keys can’t be recovered."))
            Text(key).font(.system(.callout, design: .monospaced)).textSelection(.enabled).privacySensitive()
            Toggle(rhythmText("Ya guardé mi clave", "I saved my key"), isOn: $saved)
        } else {
            SecureField(rhythmText("Clave de tus dispositivos", "Device key"), text: $key)
        }
        HStack(spacing: 18) {
            Button(creating ? rhythmText("Usar esta clave", "Use this key") : rhythmText("Conectar", "Connect")) {
                session.run {
                    try await session.connect(address: address, key: key, create: creating)
                    key = ""
                    creating = false
                    saved = false
                }
            }.disabled(key.isEmpty || address.isEmpty || (creating && !saved))
            Button(creating ? rhythmText("Cancelar", "Cancel") : rhythmText("Crear una clave…", "Create a key…")) {
                creating.toggle()
                saved = false
                key = creating ? DeviceAccount.newKey() : ""
            }
        }.modifier(AccountButtons())
        // Most people never need this. It keeps self-hosting possible.
        DisclosureGroup(rhythmText("Usar otro servidor", "Use another server")) {
            Text(rhythmText("Crea una clave distinta para cada servidor. Quien lo administra no puede leer tu tiempo, pero sí borrar lo que compartas con esa clave.",
                            "Create a different key for each server. Whoever runs it can’t read your time, but can erase what you share with that key."))
                .font(.callout).foregroundStyle(.secondary)
            TextField(rhythmText("Servidor", "Sync server"), text: $address)
                .autocorrectionDisabled()
                #if os(iOS)
                .keyboardType(.URL).textInputAutocapitalization(.never)
                #endif
        }
    }

    @ViewBuilder private func connected(_ account: DeviceAccount) -> some View {
        LabeledContent(rhythmText("Conectada a", "Connected to"), value: account.server.absoluteString)
        Toggle(rhythmText("Sumar automáticamente", "Add up automatically"), isOn: Binding(get: { session.automatic }, set: { enabled in
            session.setAutomatic(enabled)
            session.keepInSync(every: 0, capture)
        }))
        Text(session.automatic
             ? rhythmText("Mientras la app está abierta, comparte los horarios de los últimos siete días y tu meta diaria. Todo va cifrado. Los nombres de apps y sitios se quedan aquí.",
                          "While the app is open, it shares the times of your last seven days and your daily goal. Everything is encrypted. App names and sites stay here.")
             : rhythmText("Al activarlo, tu foco de hoy se suma solo en todos tus dispositivos y la clave se guarda en el llavero. Si está apagado, la clave se olvida al cerrar la app.",
                          "Turn this on to add up today’s focus across your devices and keep your key in the keychain. While it’s off, the key is forgotten when you quit."))
            .font(.callout).foregroundStyle(.secondary)
        HStack(spacing: 18) {
            Button(rhythmText("Sincronizar ahora", "Sync now")) { session.run { try await session.sync(capture) } }
            if !session.automatic {
                Button(rhythmText("Solo leer", "Read only")) { session.run { try await session.refresh() } }
            }
            Button(rhythmText("Desconectar", "Disconnect")) { session.disconnect() }
        }.modifier(AccountButtons())
        SharedTotals(session: session)
        DisclosureGroup(rhythmText("Gestionar lo compartido", "Manage shared data")) {
            Text(rhythmText("Desconectar o borrar el historial local no borra las copias compartidas. Borrar una copia compartida conserva el historial de cada dispositivo.",
                            "Disconnecting and deleting local history leave shared copies in place. Removing shared data keeps local history on every device."))
                .font(.callout).foregroundStyle(.secondary)
            Button(rhythmText("Borrar la copia de este dispositivo…", "Remove this device’s copy…"), role: .destructive) { remove = true }
                .confirmationDialog(rhythmText("¿Borrar el tiempo compartido de este dispositivo? También dejará de sumarse.",
                                               "Remove this device’s shared time? It will also stop syncing."), isPresented: $remove, titleVisibility: .visible) {
                    Button(rhythmText("Borrar copia compartida", "Remove shared copy"), role: .destructive) {
                        session.run { try await session.removeCopy() }
                    }
                }
            Button(rhythmText("Borrar todo lo compartido…", "Delete all shared data…"), role: .destructive) { delete = true }
                .confirmationDialog(rhythmText("¿Borrar el tiempo compartido de todos los dispositivos? La clave dejará de servir.",
                                               "Delete shared time from all devices? The key will stop working."), isPresented: $delete, titleVisibility: .visible) {
                    Button(rhythmText("Borrar todo", "Delete all"), role: .destructive) {
                        session.run { try await account.deleteAccount(); session.disconnect() }
                    }
                }
        }
    }
}

private struct AccountButtons: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content.buttonStyle(.bordered)
        #else
        content.buttonStyle(.borderless)
        #endif
    }
}

struct SharedTotals: View {
    @ObservedObject var session: AccountSession
    var body: some View {
        if let end = session.refreshed {
            let range = DateInterval(start: end.addingTimeInterval(-604800), end: end)
            let metrics = DeviceMetrics.combined(Array(session.snapshots.values), in: range)
            let count = session.snapshots.count
            let read = end.formatted(.dateTime.day().month().hour().minute().locale(rhythmLocale))
            VStack(alignment: .leading, spacing: 8) {
                Text(rhythmText("Últimos 7 días · \(count) \(count == 1 ? "dispositivo" : "dispositivos")",
                                "Last 7 days · \(count) \(count == 1 ? "device" : "devices")")).font(.headline)
                LabeledContent(rhythmText("Temporizador de foco", "Focus timer"), value: focusTime(Int(metrics.focusSeconds / 60)))
                LabeledContent(rhythmText("Actividad en el Mac", "Computer activity"), value: focusTime(Int(metrics.activeSeconds / 60)))
                Text(rhythmText("Leído \(read). Lo simultáneo cuenta una vez. El temporizador incluye el tiempo lejos de la pantalla.",
                                "Read \(read). Overlaps count once. Timer time includes time away from the screen."))
                    .font(.caption).foregroundStyle(.secondary)
            }.monospacedDigit()
        }
    }
}
