import SwiftUI
import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var dashboardWindow: NSWindow?
    func registerDashboard(_ window: NSWindow) {
        dashboardWindow = window
        window.isReleasedWhenClosed = false
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        dashboardWindow?.makeKeyAndOrderFront(nil)
        return true
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = AppModel.shared
        DesktopPresentation.shared.apply(model)
        DesktopPresentation.shared.syncWidget(model)
        AppBlocker.shared.start(model)
        RestScreen.shared.start(model)
        if !model.preferences.showInDock && !model.showOnboarding && !model.storageFailed {
            DispatchQueue.main.async { self.dashboardWindow?.orderOut(nil) }
        }
        // Updating a bundle in place can leave a stale Dock icon. Set it from the current asset.
        if let url = Bundle.main.url(forResource: "AtempoIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = icon
        }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        AppModel.shared.shutdown(); return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main struct AtempoApplication: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel.shared
    var body: some Scene {
        Window(model.development ? "Sielio Focus Dev" : "Sielio Focus", id: "dashboard") {
            DashboardView().environmentObject(model)
                .background(DashboardWindowRegistration(onAttach: delegate.registerDashboard))
                .tint(AtempoTheme.accent).preferredColorScheme(model.preferences.appearance.scheme)
                .frame(minWidth: 850, minHeight: 620)
        }
        .defaultSize(width: 1080, height: 760)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Start Focus") { model.startFocus() }.keyboardShortcut("f", modifiers: [.command, .shift])
                Button(model.timer.phase == .paused ? "Resume Timer" : "Pause Timer") {
                    if model.timer.phase == .paused { model.resume() } else { model.pause() }
                }.keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(model.timer.phase == .ready)
                Button(model.timer.absence == nil ? model.leaving.action : rhythmText("Ya volví", "I’m Back")) {
                    if model.timer.absence == nil { model.leave(model.leaving) } else { model.comeBack() }
                }.keyboardShortcut("l", modifiers: [.command, .shift])
                if model.preferences.work.enabled {
                    Button(model.work.current == nil ? "Check In" : "Check Out") {
                        if model.work.current == nil { model.checkIn() } else { model.checkOut() }
                    }.keyboardShortcut("i", modifiers: [.command, .shift])
                }
            }
        }
        #if !ATEMPO_DEV
        MenuBarExtra {
            TripPanel().environmentObject(model)
                .tint(AtempoTheme.accent).preferredColorScheme(model.preferences.appearance.scheme)
        } label: {
            HStack(spacing: 5) {
                Image(nsImage: AtempoMark.menuImage).renderingMode(.template)
                if let absence = model.timer.absence {
                    Image(systemName: absence.reason.symbol)
                    Text(absence.back.trip).monospacedDigit()
                } else if model.timer.phase != .ready { Text(model.timerLabel).monospacedDigit() }
            }.accessibilityLabel(model.timer.absence.map { "Sielio Focus, \($0.spoken)" }
                ?? "Sielio Focus, \(model.timer.phase == .ready ? "ready" : model.menuLabel)")
        }
        .menuBarExtraStyle(.window)
        #endif
    }
}

private struct DashboardWindowRegistration: NSViewRepresentable {
    var onAttach: (NSWindow) -> Void
    func makeNSView(context: Context) -> RegistrationView { RegistrationView(onAttach: onAttach) }
    func updateNSView(_ view: RegistrationView, context: Context) { view.onAttach = onAttach }
    final class RegistrationView: NSView {
        var onAttach: (NSWindow) -> Void
        init(onAttach: @escaping (NSWindow) -> Void) { self.onAttach = onAttach; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onAttach(window) }
        }
    }
}
