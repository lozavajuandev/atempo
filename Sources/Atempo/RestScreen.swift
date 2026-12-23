import AppKit
import AtempoCore
import Combine
import SwiftUI

/// Puts the break in front of the person when focus ends, on every display, with a short warning first.
/// The model decides what happens. This only shows it.
@MainActor final class RestScreen {
    static let shared = RestScreen()
    /// Where the curtains go. Replaced only to check them away from a real display.
    var displays: () -> [NSRect] = { NSScreen.screens.map(\.frame) }
    private(set) var curtains: [CoverPanel] = []
    /// The small panel at the top of the display, and what it says.
    private(set) var warning: NSPanel?
    private var notice: Notice?
    private enum Notice: Equatable { case rest, work(AppModel.WorkCard.Kind) }
    private weak var model: AppModel?
    private var began = Date()
    private var observers: [NSObjectProtocol] = []
    private var subscriptions: Set<AnyCancellable> = []

    /// Called once at launch by the app itself. Tests never cover a display.
    func start(_ model: AppModel) {
        guard self.model == nil else { return }
        self.model = model
        model.$rest.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.update() }.store(in: &subscriptions)
        Publishers.CombineLatest3(model.$now, model.$timer, model.$workCard).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.warn() }.store(in: &subscriptions)
        observers = [
            NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.rearrange() }
            },
            // Typing never reaches an app behind the curtain.
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.takeKeyboard() }
            }
        ]
    }

    /// Reads the latest state, so a break that leads straight to focus never flashes a screen in between.
    private func update() {
        if model?.rest == nil {
            curtains.forEach { $0.fadeOut(0.5) }
            curtains = []
        } else if curtains.isEmpty {
            began = Date()
            cover()
            // The first frame takes a moment to draw. Let it happen unseen, or the fade would skip ahead.
            curtains.forEach { $0.displayIfNeeded() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.curtains.forEach { $0.fadeIn(0.7) } }
        }
    }
    private func cover() {
        guard let model else { return }
        curtains = displays().map { frame in
            CoverPanel(over: frame, title: rhythmText("Descanso de Sielio Focus", "Sielio Focus break"),
                       appearance: model.preferences.appearance, content: RestScene(began: began).environmentObject(model))
        }
        curtains.forEach { $0.orderFrontRegardless() }
        takeKeyboard()
    }
    /// A display was connected or removed. The hiker stays where he was.
    private func rearrange() {
        guard !curtains.isEmpty, curtains.map(\.frame) != displays() else { return }
        curtains.forEach { $0.orderOut(nil); $0.contentView = nil }
        cover()
        curtains.forEach { $0.alphaValue = 1 }
    }
    private func takeKeyboard() {
        guard !curtains.isEmpty else { return }
        let front = NSScreen.main?.frame
        let key = { [weak self] in
            guard let self else { return }
            (self.curtains.first { $0.frame == front } ?? self.curtains.first)?.makeKey()
        }
        key()
        // An app coming forward underneath asks for the keyboard a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { key() }
    }

    /// A break about to start goes before a question about the workday.
    private func warn() {
        let wanted: Notice? = model?.restWarning != nil ? .rest : model?.workCard.map { .work($0.kind) }
        guard let model, wanted != notice else { return }
        warning?.orderOut(nil)
        warning = nil
        notice = nil
        guard let wanted, let screen = NSScreen.main?.visibleFrame ?? displays().first else { return }
        notice = wanted
        let title: String, content: NSView
        switch wanted {
        case .rest:
            title = rhythmText("El descanso empieza pronto", "Your break starts soon")
            content = ClickThroughHost(rootView: RestWarning().environmentObject(model))
        case .work(let kind):
            let card = WorkPromptCard(kind: kind)
            title = card.title
            content = ClickThroughHost(rootView: card.environmentObject(model))
        }
        let size = content.fittingSize
        let panel = NSPanel(contentRect: NSRect(x: screen.midX - size.width / 2, y: screen.maxY - size.height - 10,
                                                width: size.width, height: size.height),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = title
        panel.appearance = model.preferences.appearance.native
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = content
        panel.alphaValue = 0
        warning = panel
        panel.orderFrontRegardless()
        panel.appear(in: 0.4)
        AccessibilityNotification.Announcement(panel.title).post()
    }
}

/// The warning never takes the keyboard, so its buttons answer to the first click.
private final class ClickThroughHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A small heads-up before the screen is covered, with time to finish a sentence.
struct RestWarning: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let left = ceil(model.restWarning ?? 0)
        HStack(spacing: 14) {
            TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion)) { _ in
                Hiker(elapsed: ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy: 2500), walking: !reduceMotion,
                      x: 0, terrainSize: CGSize(width: 1_000_000, height: 1)).frame(width: 30, height: 36)
            }.accessibilityHidden(true)
            Text(rhythmText("Descanso en \(Int(left)) s", "Break in \(Int(left)) s"))
                .font(AtempoTheme.heading(18)).monospacedDigit().frame(minWidth: 132, alignment: .leading)
            HStack(spacing: 4) {
                action("+1 min", rhythmText("Un minuto más de foco", "One more minute of focus")) { model.extendFocus(minutes: 1) }
                action("+5 min", rhythmText("Cinco minutos más de foco", "Five more minutes of focus")) { model.extendFocus(minutes: 5) }
            }
            Button { model.restNow() } label: {
                Text(rhythmText("Descansar ya", "Rest now")).fontWeight(.medium).padding(.horizontal, 14).frame(height: 30)
                    .foregroundStyle(AtempoTheme.onAccent).background(AtempoTheme.accent, in: Capsule()).contentShape(Capsule())
            }
        }
        .buttonStyle(.plain).fixedSize()
        .padding(.leading, 14).padding(.trailing, 13).padding(.vertical, 9)
        .foregroundStyle(AtempoTheme.ink)
        .background(AtempoTheme.paper, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(AtempoTheme.line))
    }
    private func action(_ title: String, _ label: String, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).monospacedDigit().foregroundStyle(AtempoTheme.muted).padding(.horizontal, 9).frame(height: 30).contentShape(Rectangle())
        }.accessibilityLabel(label)
    }
}
