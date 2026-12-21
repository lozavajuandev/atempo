import AtempoCore
import SwiftUI

/// Pick apps by their icon. A paused one fades back, the way it does during a session.
struct BlockedAppPicker: View {
    @Binding var selection: [BlockedApp]
    @State private var catalog: [AppCatalog.Entry]?
    @State private var search = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(selection: Binding<[BlockedApp]>, catalog: [AppCatalog.Entry]? = nil) {
        _selection = selection
        _catalog = State(initialValue: catalog)
    }

    private var entries: [AppCatalog.Entry] {
        let installed = catalog ?? []
        // Keep an app on the list reachable after it is uninstalled, so it can still be removed.
        let missing = selection.filter { app in !installed.contains { $0.id.caseInsensitiveCompare(app.id) == .orderedSame } }
            .map { AppCatalog.Entry(app: $0, distracting: true) }
        let all = (catalog == nil ? [] : missing) + installed
        return search.isEmpty ? all : all.filter { $0.app.name.localizedStandardContains(search) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(AtempoTheme.muted).accessibilityHidden(true)
                TextField(rhythmText("Buscar una app", "Find an app"), text: $search).textFieldStyle(.plain)
                if !selection.isEmpty {
                    Text(rhythmText(selection.count == 1 ? "1 elegida" : "\(selection.count) elegidas", "\(selection.count) chosen")).monospacedDigit().foregroundStyle(AtempoTheme.muted)
                }
            }.font(.body).padding(.bottom, 8)
                .overlay(alignment: .bottom) { Rectangle().fill(AtempoTheme.line).frame(height: 1) }
            if catalog == nil {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 120)
            } else if entries.isEmpty {
                Text(rhythmText("No hay ninguna app con ese nombre.", "No app has that name.")).foregroundStyle(AtempoTheme.muted)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                let usual = entries.filter(\.distracting), rest = entries.filter { !$0.distracting }
                if !usual.isEmpty { grid(usual, title: rhythmText("Suelen distraer", "Often distracting")) }
                if !rest.isEmpty { grid(rest, title: rhythmText("Otras apps", "Other apps")).padding(.top, usual.isEmpty ? 0 : 8) }
            }
        }
        .task {
            guard catalog == nil else { return }
            let elsewhere = AppCatalog.elsewhere()
            catalog = await Task.detached(priority: .userInitiated) { AppCatalog.installed(extra: elsewhere) }.value
        }
    }

    private func grid(_ entries: [AppCatalog.Entry], title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74, maximum: 110), spacing: 6)], spacing: 10) {
                ForEach(entries) { tile($0.app) }
            }
        }
    }

    private func tile(_ app: BlockedApp) -> some View {
        let paused = selection.contains { $0.id.caseInsensitiveCompare(app.id) == .orderedSame }
        return Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) {
                var list = BlockList(apps: selection)
                list.toggle(app)
                selection = list.apps
            }
        } label: {
            VStack(spacing: 5) {
                AppIdentityView(bundleID: app.id, name: app.name, iconOnly: true, size: 42)
                    .saturation(paused ? 0 : 1).opacity(paused ? 0.34 : 1).blur(radius: paused ? 0.6 : 0)
                    .overlay(alignment: .bottomTrailing) {
                        if paused {
                            Image(systemName: "pause.circle.fill").font(.title2).symbolRenderingMode(.palette)
                                .foregroundStyle(AtempoTheme.onAccent, AtempoTheme.accent).offset(x: 5, y: 4)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                Text(app.name).font(.caption).foregroundStyle(paused ? AtempoTheme.ink : AtempoTheme.muted)
                    .fontWeight(paused ? .medium : .regular).lineLimit(1).truncationMode(.tail)
            }.frame(maxWidth: .infinity).padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(app.name)
        .accessibilityElement(children: .ignore).accessibilityLabel(app.name).accessibilityAddTraits(paused ? [.isButton, .isSelected] : .isButton)
    }
}

/// Settings → Focus.
struct BlockingSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var choosing = false

    var body: some View {
        Toggle(rhythmText("Bloquear apps durante las sesiones", "Block apps during focus"), isOn: Binding(
            get: { model.preferences.blocking.enabled }, set: { on in
                model.changePreferences { $0.blocking.enabled = on }
                if on && model.preferences.blocking.apps.isEmpty { choosing = true }
            }))
        HStack(spacing: 12) {
            if model.preferences.blocking.apps.isEmpty {
                Text(rhythmText("Ninguna app elegida", "No apps chosen")).foregroundStyle(AtempoTheme.muted)
            } else { BlockedIcons(apps: model.preferences.blocking.apps, size: 24, limit: 9) }
            Spacer()
            Button(rhythmText("Elegir apps…", "Choose apps…")) { choosing = true }
        }
        Text(rhythmText("Sielio Focus oculta la app y te invita a respirar. Nunca la cierra.",
                        "Sielio Focus hides the app and invites you to breathe. It never quits it."))
            .font(.caption).foregroundStyle(AtempoTheme.muted)
            .sheet(isPresented: $choosing) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(rhythmText("¿Qué te distrae?", "What pulls you away?")).font(AtempoTheme.heading(27))
                    ScrollView {
                        BlockedAppPicker(selection: Binding(get: { model.preferences.blocking.apps },
                                                            set: { apps in model.changePreferences { $0.blocking.apps = apps } }))
                            .padding(.trailing, 12)
                    }
                    HStack {
                        Spacer()
                        Button(rhythmText("Listo", "Done")) { choosing = false }.buttonStyle(BrandedActionStyle()).keyboardShortcut(.defaultAction)
                    }
                }.padding(26).frame(width: 520, height: 520)
                    .foregroundStyle(AtempoTheme.ink).background(AtempoTheme.paper).tint(AtempoTheme.accent)
            }
    }
}

struct BlockedIcons: View {
    let apps: [BlockedApp]
    var size: CGFloat = 18
    var limit = 5
    var body: some View {
        HStack(spacing: size * 0.22) {
            ForEach(apps.prefix(limit)) { AppIdentityView(bundleID: $0.id, name: $0.name, iconOnly: true, size: size).help($0.name) }
            if apps.count > limit { Text("+\(apps.count - limit)").monospacedDigit().foregroundStyle(AtempoTheme.muted) }
        }.accessibilityElement(children: .ignore).accessibilityLabel(apps.map(\.name).formatted(.list(type: .and)))
    }
}

/// Under the timer: what will pause, or what is paused right now.
struct BlockingLine: View {
    @EnvironmentObject private var model: AppModel
    let compact: Bool

    var body: some View {
        let list = model.preferences.blocking
        if list.enabled, (model.timer.session?.kind ?? model.timer.nextKind) == .focus {
            if list.apps.isEmpty {
                if !compact {
                    Button(rhythmText("Elige qué apps pausar…", "Choose apps to pause…")) { model.showSettings(.focus) }.buttonStyle(.borderless)
                }
            } else {
                HStack(spacing: 10) {
                    BlockedIcons(apps: list.apps, limit: compact ? 4 : 6)
                    Text(status(list)).foregroundStyle(AtempoTheme.muted)
                }.font(compact ? .caption : .subheadline).accessibilityElement(children: .combine)
            }
        }
    }
    private func status(_ list: BlockList) -> String {
        switch model.timer.phase {
        case .ready: return rhythmText("Se pausan al empezar", "Pause when you start")
        case .running: return rhythmText("Apps en pausa", "Apps paused")
        case .paused: return rhythmText("Disponibles hasta que continúes", "Available until you resume")
        }
    }
}

struct SiteBlockingSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var entry = ""
    @State private var issue: String?
    private var sites: SiteBlockList { model.preferences.sites }

    var body: some View {
        Toggle(rhythmText("Bloquear sitios durante las sesiones", "Block websites during focus"),
               isOn: Binding(get: { sites.enabled }, set: { on in model.changePreferences { $0.sites.enabled = on } }))
        if sites.enabled {
            HStack {
                TextField(rhythmText("Dominio o enlace", "Domain or link"), text: $entry,
                          prompt: Text("youtube.com"))
                    .onSubmit(add).onChange(of: entry) { issue = nil }
                Button(rhythmText("Añadir", "Add"), action: add)
                    .disabled(entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let issue { Text(issue).foregroundStyle(.red).font(.callout) }
            ForEach(sites.domains, id: \.self) { domain in
                HStack {
                    Label(domain, systemImage: "globe").lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button(rhythmText("Quitar", "Remove")) { model.changePreferences { $0.sites.remove(domain) } }
                        .accessibilityLabel(rhythmText("Quitar \(domain)", "Remove \(domain)"))
                }
            }
            Text(rhythmText("Incluye subdominios. Elige los navegadores y permite Automatización al navegar durante una sesión. Solo se comprueba la pestaña activa, incluso en ventanas privadas. El bloqueo no activa el registro.",
                            "Includes subdomains. Choose browsers and allow Automation when browsing during focus. Only the active tab is checked, including private windows. Blocking doesn’t enable tracking."))
                .font(.caption).foregroundStyle(AtempoTheme.muted)
            ForEach(SupportedBrowser.allCases) { browser in
                browserRow(browser)
            }
            if sites.browsers.isEmpty {
                Text(rhythmText("Elige al menos un navegador para activar el bloqueo.", "Select at least one browser to enable blocking."))
                    .font(.callout)
            }
        }
    }

    private func browserRow(_ browser: SupportedBrowser) -> some View {
        let id = browser.rawValue
        let selected = sites.browsers.contains(id)
        let excluded = RuleResolver.isExcluded(ActivityIdentity(bundleID: id, appName: browser.name), rules: model.preferences.rules)
        let blocked = model.preferences.blocking.enabled && model.preferences.blocking.app(id) != nil
        return VStack(alignment: .leading, spacing: 5) {
            Toggle(isOn: Binding(get: { selected }, set: { on in
                model.changePreferences { p in
                    if on { p.sites.browsers.insert(id) } else { p.sites.browsers.remove(id) }
                }
            })) { AppIdentityView(bundleID: id, name: browser.name) }
            if selected {
                if blocked { Text(rhythmText("Ya bloqueas la app completa.", "You already block this entire app.")) }
                else if excluded { Text(rhythmText("Navegador excluido en Apps & sites. No se comprobarán pestañas.", "Browser excluded in Apps & sites. Tabs won’t be checked.")) }
                else if let status = model.siteStatus[browser] {
                    switch status {
                    case .connected: Text(rhythmText("Conectado", "Connected"))
                    case .unavailable, .denied:
                        HStack {
                            Text(status == .denied
                                 ? rhythmText("Sin acceso. Revisa Privacidad y seguridad → Automatización.", "Access denied. Check Privacy & Security → Automation.")
                                 : rhythmText("No se pudo consultar la pestaña.", "Could not check the tab."))
                            Button(rhythmText("Reintentar", "Retry")) { model.retryBrowser(browser) }
                        }
                    }
                }
            }
        }.font(.callout)
    }

    private func add() {
        guard let domain = SiteBlockList.domain(entry) else {
            issue = rhythmText("Escribe un dominio como youtube.com o pega un enlace web.", "Enter a domain like youtube.com or paste a web link.")
            return
        }
        guard !sites.domains.contains(domain) else {
            issue = rhythmText("Ese dominio ya está en la lista.", "That domain is already listed.")
            return
        }
        if model.changePreferences({ $0.sites.add(entry) }) { entry = ""; issue = nil }
    }
}
