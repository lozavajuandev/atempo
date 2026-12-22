import AppKit
import SwiftUI
import WidgetKit

enum DesktopWidgetSize: String, Codable, CaseIterable {
    case off, small, medium
}

extension AppModel {
    var widgetState: TimerDisplay {
        let running = timer.phase == .running, elapsed = timer.elapsed(at: monotonic), left = remaining
        return TimerDisplay(title: timerTitle, duration: timer.planned(preferences.timerConfiguration), remaining: left ?? elapsed,
                            deadline: running ? left.map { Date().addingTimeInterval($0) } : nil,
                            paused: timer.phase == .paused, appearance: preferences.appearance,
                            since: running && left == nil ? Date().addingTimeInterval(-elapsed) : nil)
    }
}

@MainActor final class DesktopPresentation {
    static let shared = DesktopPresentation()
    private var panel: NSPanel?
    private var lastState: TimerDisplay?

    func apply(_ model: AppModel) {
        NSApp.appearance = model.preferences.appearance.native
        let policy: NSApplication.ActivationPolicy = model.preferences.showInDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy, !NSApp.setActivationPolicy(policy) {
            model.errorMessage = "Could not change Dock visibility. Try restarting Sielio Focus."
        }
        let size = model.preferences.desktopWidget
        guard size != .off else {
            panel?.orderOut(nil)
            panel = nil
            return
        }
        let wide = size == .medium
        let window = panel ?? NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                      backing: .buffered, defer: false)
        let frame = NSSize(width: wide ? 338 : 158, height: 158)
        window.appearance = model.preferences.appearance.native
        window.title = "Sielio Focus timer"
        window.hasShadow = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isMovableByWindowBackground = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.contentView = NSHostingView(rootView: DesktopTimer(wide: wide).environmentObject(model))
        if panel == nil {
            if let screen = NSScreen.main?.visibleFrame {
                window.setFrameTopLeftPoint(NSPoint(x: screen.minX + 22, y: screen.maxY - 22))
            }
            if !model.preview { window.setFrameAutosaveName("AtempoDesktopTimer") }
        }
        // Autosave can restore a frame from the other size. Only its position should persist.
        window.setContentSize(frame)
        if let screen = window.screen?.visibleFrame {
            let origin = window.frame.origin
            window.setFrameOrigin(NSPoint(x: max(screen.minX, min(origin.x, screen.maxX - frame.width)),
                                          y: max(screen.minY, min(origin.y, screen.maxY - frame.height))))
        }
        panel = window
        window.orderFrontRegardless()
    }

    func syncWidget(_ model: AppModel) {
        guard !model.preview, let file = TimerDisplay.file else { return }
        let state = model.widgetState
        guard lastState?.matches(state) != true else { return }
        do {
            try JSONEncoder().encode(state).write(to: file, options: .atomic)
            lastState = state
            WidgetCenter.shared.reloadTimelines(ofKind: TimerDisplay.widgetKind)
        } catch {
            model.errorMessage = "The desktop widget could not update. " + error.localizedDescription
        }
    }
}

private struct DesktopTimer: View {
    @EnvironmentObject private var model: AppModel
    let wide: Bool
    var body: some View {
        TimerWidgetFace(state: model.widgetState, date: Date(), wide: wide)
            .frame(width: wide ? 338 : 158, height: 158)
            .background(AtempoTheme.paper, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
            .allowsHitTesting(false)
    }
}
