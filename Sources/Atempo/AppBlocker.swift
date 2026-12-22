import AppKit
import AtempoCore
import Combine
import SwiftUI

/// Watches which app comes forward during focus. A paused app is hidden, never closed, so unsaved work stays as it was.
/// Workspace events and hiding need no extra permission.
@MainActor final class AppBlocker: ObservableObject {
    static let shared = AppBlocker()
    /// The app behind the pause on screen.
    @Published private(set) var covered: BlockedApp?
    @Published private(set) var siteBrowser: SupportedBrowser?
    private var openingTab = false
    private var gate = PauseGate()
    private var panel: CoverPanel?
    private weak var model: AppModel?
    private var quietUntil: TimeInterval = 0
    private var observer: NSObjectProtocol?
    private var subscriptions: Set<AnyCancellable> = []

    /// Called once at launch by the app itself. Tests and sample previews never watch or hide other apps.
    func start(_ model: AppModel) {
        guard self.model == nil, !model.preview || model.development else { return }
        self.model = model
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor in self?.came(forward: app) }
        }
        // Starting, resuming or editing the list clears what is already open. No pause appears, since nobody opened it.
        Publishers.CombineLatest(model.$timer, model.$preferences)
            .map { timer, preferences in preferences.blocking.active(during: timer) ? preferences.blocking.apps : [] }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak model] apps in
                guard let self, let model else { return }
                if apps.isEmpty {
                    self.gate.end()
                    if self.siteBrowser == nil { self.close() }
                    return
                }
                self.quietUntil = model.monotonic + PauseGate.settling
                self.hideBlocked()
            }.store(in: &subscriptions)
        Publishers.CombineLatest(model.$timer, model.$preferences)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] timer, settings in
                guard let self, let browser = self.siteBrowser, let name = self.covered?.name else { return }
                if SiteCheck(front: browser.rawValue, preferences: settings, timer: timer, generation: 0) == nil ||
                    !settings.sites.domains.contains(name) { self.close() }
            }.store(in: &subscriptions)
        // An app can take several seconds to launch and draw its window after it became active.
        model.$now.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self, let model = self.model, model.monotonic > self.quietUntil,
                  model.preferences.blocking.active(during: model.timer) else { return }
            let front = NSWorkspace.shared.frontmostApplication
            if let id = front?.bundleIdentifier, model.preferences.blocking.app(id) != nil { self.came(forward: front) }
        }.store(in: &subscriptions)
    }

    private func came(forward app: NSRunningApplication?) {
        guard let model, let id = app?.bundleIdentifier else { return }
        if let browser = siteBrowser {
            if browser.rawValue == id { takeKeyboard(); return }
            close()
        }
        switch gate.front(id, in: model.preferences.blocking, during: model.timer, at: model.monotonic) {
        case .none: break
        case .cover(let app): show(app); hideBlocked()
        case .hold: takeKeyboard()
        case .uncover: close()
        }
    }

    private func hideBlocked() {
        guard let model, model.preferences.blocking.active(during: model.timer) else { return }
        for app in NSWorkspace.shared.runningApplications {
            if let id = app.bundleIdentifier, model.preferences.blocking.app(id) != nil, !app.isHidden { app.hide() }
        }
    }

    func showSite(_ rule: String, in browser: SupportedBrowser) {
        guard panel == nil, model != nil else { return }
        siteBrowser = browser
        show(BlockedApp(id: browser.rawValue, name: rule))
    }

    /// Back to whatever was open before. Hiding the paused app already brought it forward.
    func goBack() {
        if let browser = siteBrowser, let model, let panel {
            guard !openingTab else { return }
            openingTab = true
            let windowID = ObjectIdentifier(panel)
            model.browsers.newTab(in: browser) { [weak self] opened in
                Task { @MainActor in
                    guard let self, let panel = self.panel, ObjectIdentifier(panel) == windowID else { return }
                    if !opened, let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == browser.rawValue {
                        front.hide()
                        self.model?.errorMessage = rhythmText("No se pudo abrir otra pestaña. Se ocultó el navegador sin cerrarlo.",
                                                             "Could not open another tab. The browser was hidden without quitting.")
                    }
                    self.close()
                }
            }
            return
        }
        gate.end()
        hideBlocked()
        close()
    }

    /// Stops the focus clock, so time in the app never counts as focus.
    func pauseSessionAndOpen() {
        guard panel != nil, let model, let app = covered else { return }
        model.pause()
        if siteBrowser != nil { close(); return }
        gate.end()
        close()
        NSRunningApplication.runningApplications(withBundleIdentifier: app.id).forEach { $0.unhide() }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    #if ATEMPO_DEV
    /// Look at the pause without starting a session. Nothing is hidden.
    func rehearse(_ app: BlockedApp) { show(app) }
    #endif

    private func show(_ app: BlockedApp) {
        if covered != app { covered = app }
        guard panel == nil else { return }
        guard let model, let screen = NSScreen.main ?? NSScreen.screens.first else {
            siteBrowser = nil
            covered = nil
            return
        }
        let window = CoverPanel(over: screen.frame, title: rhythmText("Pausa de Sielio Focus", "Sielio Focus pause"),
                                appearance: model.preferences.appearance, content: PauseScene(blocker: self).environmentObject(model))
        panel = window
        window.makeKeyAndOrderFront(nil)
        window.fadeIn(0.28)
        takeKeyboard()
    }

    /// The app that comes forward underneath also asks for the keyboard. Keep typing from reaching it unseen.
    private func takeKeyboard() {
        panel?.makeKey()
        for delay in [0.25, PauseGate.settling] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.panel?.makeKey() }
        }
    }

    private func close() {
        openingTab = false
        siteBrowser = nil
        guard let window = panel else { covered = nil; return }
        panel = nil
        window.fadeOut(0.24) { if self.panel == nil { self.covered = nil } }
    }
}

extension NSPanel {
    /// Fades in. With a locked or sleeping display the fade never advances, and a window left transparent
    /// would still take every click, so it always ends up opaque.
    func appear(in duration: TimeInterval, while wanted: @escaping @MainActor () -> Bool = { true }) {
        NSAnimationContext.runAnimationGroup { $0.duration = duration; animator().alphaValue = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.1) { [weak self] in
            guard let self, wanted(), self.alphaValue < 1 else { return }
            self.alphaValue = 1
        }
    }
}

/// Covers one display without bringing Sielio Focus forward.
final class CoverPanel: NSPanel {
    convenience init(over frame: NSRect, title: String, appearance: Appearance, content: some View) {
        self.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.title = title
        self.appearance = appearance.native
        backgroundColor = NSColor(AtempoTheme.paper)
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        hasShadow = false
        animationBehavior = .none
        // Over the Dock and menu bar, and below system prompts.
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = NSHostingView(rootView: content)
        setFrame(frame, display: true)
        alphaValue = 0
    }
    /// Borderless windows refuse the keyboard by default. Return and Escape have to work here.
    override var canBecomeKey: Bool { true }
    /// Someone may still be typing when the panel appears. Ignore those keys without a beep for each one.
    override func noResponder(for eventSelector: Selector) {}

    private var leaving = false
    func fadeIn(_ duration: TimeInterval) { appear(in: duration) { [weak self] in self?.leaving == false } }
    func fadeOut(_ duration: TimeInterval, then done: @escaping @MainActor () -> Void = {}) {
        leaving = true
        ignoresMouseEvents = true
        // AppKit may skip the completion callback when a display is locked or
        // the window never became visible. Never leave the next pause waiting.
        NSAnimationContext.runAnimationGroup { $0.duration = duration; animator().alphaValue = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            self.orderOut(nil)
            self.contentView = nil
            done()
        }
    }
}

/// Apps installed on this Mac, read when the picker opens and kept in memory only.
enum AppCatalog {
    struct Entry: Identifiable, Equatable, Sendable {
        let app: BlockedApp
        /// Its own category says it is social, entertainment, news, music or a game.
        let distracting: Bool
        var id: String { app.id }
    }

    /// Pausing these would leave the person without a way to manage the Mac or Sielio Focus.
    static func essential(_ id: String) -> Bool {
        let id = id.lowercased()
        return id.hasPrefix("org.atempo.") || ["com.apple.finder", "com.apple.systempreferences", "com.apple.apps.launcher",
                                               "com.apple.exposelauncher", "com.apple.backup.launcher"].contains(id)
    }

    static func installed(in folders: [URL]? = nil, extra: [URL] = []) -> [Entry] {
        let manager = FileManager.default
        func contents(_ url: URL) -> [URL] {
            (try? manager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        }
        var bundles = extra
        for folder in folders ?? [URL(fileURLWithPath: "/Applications"), manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications")] {
            for item in contents(folder) {
                // One level down reaches suites and web apps saved by a browser.
                if item.pathExtension == "app" { bundles.append(item) }
                else if item.hasDirectoryPath { bundles += contents(item).filter { $0.pathExtension == "app" } }
            }
        }
        if folders == nil { bundles += contents(URL(fileURLWithPath: "/System/Applications")).filter { $0.pathExtension == "app" } }
        let apple = { (entry: Entry) in entry.id.lowercased().hasPrefix("com.apple.") }
        var seen: Set<String> = []
        return bundles.compactMap { url -> Entry? in
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, !essential(id),
                  seen.insert(id.lowercased()).inserted,
                  // Some system apps are on disk but unavailable in this region.
                  folders != nil || NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil else { return nil }
            let name = manager.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards])
            let category = bundle.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String ?? ""
            return Entry(app: BlockedApp(id: id, name: name), distracting: distracts(category, id: id))
        }.sorted {
            if $0.distracting != $1.distracting { return $0.distracting }
            // What someone chose to install says more than what came with the Mac.
            if $0.distracting, apple($0) != apple($1) { return apple($1) }
            return $0.app.name.localizedStandardCompare($1.app.name) == .orderedAscending
        }
    }

    private static func distracts(_ category: String, id: String) -> Bool {
        let kind = category.replacingOccurrences(of: "public.app-category.", with: "")
        return kind.hasSuffix("games") || ["social-networking", "entertainment", "news", "music"].contains(kind)
            // Widely used apps that declare no category, or a work one.
            || ["com.tinyspeck.slackmacgap", "com.hnc.discord", "com.spotify.client", "com.apple.tv", "com.apple.podcasts"].contains(id.lowercased())
    }

    /// Running apps and Safari can live outside the Applications folders.
    @MainActor static func elsewhere() -> [URL] {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleURL)
        return running + [NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari")].compactMap { $0 }
    }
}
