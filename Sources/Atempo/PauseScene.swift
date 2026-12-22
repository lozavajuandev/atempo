import AtempoCore
import SwiftUI

/// What appears instead of a paused app: the hiker, waiting at today's point on the trail, and room for one breath.
struct PauseScene: View {
    @ObservedObject var blocker: AppBlocker
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var headingFocused: Bool
    @State private var breath: Date?
    @State private var open = false
    @State private var breathed: Bool

    init(blocker: AppBlocker, breathed: Bool = false) {
        self.blocker = blocker
        _breathed = State(initialValue: breathed)
    }

    private var app: BlockedApp { blocker.covered ?? BlockedApp(id: "", name: "") }
    private var task: String { model.preferences.taskEnabled ? model.task : "" }
    private var minutesLeft: Int? { model.remaining.map { max(1, Int(ceil($0 / 60))) } }

    var body: some View {
        GeometryReader { proxy in
            let trail = Self.trail(in: proxy.size)
            ZStack(alignment: .top) {
                still(trail)
                words.frame(width: min(560, proxy.size.width - 80))
                    .padding(.top, trail.maxY + 18)
                    .animation(open ? .easeOut(duration: 0.6) : .easeInOut(duration: 0.8).delay(reduceMotion ? 0 : 1)) {
                        $0.opacity(open ? 0 : 1)
                    }
                    .allowsHitTesting(breath == nil).accessibilityHidden(breath != nil)
                if let breath {
                    BreathScene(start: breath, origin: trail, open: open, guide: .pause, onOpen: {
                        withAnimation(.easeInOut(duration: reduceMotion ? 0.5 : 1.8)) { open = true }
                    }, onFinish: finishBreath) { Landscape(progress: progress) }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(AtempoTheme.ink).background(AtempoTheme.paper).ignoresSafeArea()
        .tint(AtempoTheme.accent)
        .onAppear { headingFocused = true }
    }

    /// Sized to leave the words and both actions on screen, down to a 13-inch display.
    static func trail(in size: CGSize) -> CGRect {
        let height = min(size.height * 0.39, 430, size.width * 0.4)
        return CGRect(x: size.width / 2 - height, y: max(16, (size.height - height - 325) / 2), width: height * 2, height: height)
    }
    private var progress: Double { AscentTrail.progress(model.timer, at: model.monotonic) }

    private func still(_ trail: CGRect) -> some View {
        let moon = SetupMoon.frame(in: trail)
        return ZStack {
            Landscape(progress: progress).frame(width: trail.width, height: trail.height).position(x: trail.midX, y: trail.midY)
            MoonDust(fullness: 0, loose: 0)
                .frame(width: moon.width * MoonDust.reach, height: moon.height * MoonDust.reach)
                .position(x: moon.midX, y: moon.midY)
        }.opacity(breath == nil || reduceMotion && !open ? 1 : 0).accessibilityHidden(true)
    }

    private var words: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                AppIdentityView(bundleID: app.id, name: app.name, iconOnly: true, size: 26)
                Text(rhythmText("\(app.name) en pausa", "\(app.name) is paused")).lineLimit(1).truncationMode(.middle)
            }.font(.title3).foregroundStyle(AtempoTheme.muted).accessibilityElement(children: .combine)
            Text(heading).font(AtempoTheme.heading(heading.count > 30 ? 32 : 44)).tracking(heading.count > 30 ? -0.5 : -0.9).multilineTextAlignment(.center).lineLimit(3)
                .minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
            Text(detail).font(.title3).lineSpacing(4).foregroundStyle(AtempoTheme.muted).multilineTextAlignment(.center)
                .frame(maxWidth: 440).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            actions.padding(.top, 34)
        }
    }

    private var heading: String {
        guard breathed else { return rhythmText("Un paso a la vez.", "One step at a time.") }
        return task.isEmpty ? rhythmText("El sendero sigue aquí.", "The trail is still here.") : rhythmText("«\(task)»", "“\(task)”")
    }
    private var detail: String {
        guard breathed else {
            return rhythmText("Date un momento para recordar qué querías hacer.", "Take a moment to remember what you set out to do.")
        }
        let left = switch minutesLeft {
        case nil: rhythmText("Tu sesión sigue abierta, sin prisa.", "Your session is still open. There’s no rush.")
        case 1?: rhythmText("Queda 1 minuto de esta sesión.", "There is 1 minute left in this session.")
        case let minutes?: rhythmText("Quedan \(minutes) minutos de esta sesión.", "There are \(minutes) minutes left in this session.")
        }
        return left + " " + rhythmText("Ten paciencia contigo: basta con un paso pequeño.", "Be patient with yourself. One small step is enough.")
    }

    private var actions: some View {
        VStack(spacing: 8) {
            // The shortcut stays alive under the breath, so the action checks for it.
            Button { if !breathed { breathe() } else if breath == nil { blocker.goBack() } } label: {
                HStack(spacing: 9) {
                    if !breathed { Image(systemName: "wind").accessibilityHidden(true) }
                    Text(breathed ? back : rhythmText("Respirar un momento", "Take a breath"))
                }.font(.title3.weight(.medium)).frame(width: 300, height: 50)
                    .foregroundStyle(AtempoTheme.onAccent).background(AtempoTheme.accent, in: Capsule()).contentShape(Capsule())
            }.keyboardShortcut(.defaultAction)
            HStack(spacing: 26) {
                if breathed {
                    quiet(rhythmText("Respirar otra vez", "Breathe again"), action: breathe)
                    quiet(blocker.siteBrowser == nil ? rhythmText("Pausar la sesión y abrir \(app.name)", "Pause the session and open \(app.name)") :
                          rhythmText("Pausar la sesión y ver el sitio", "Pause focus and view the site"), action: blocker.pauseSessionAndOpen)
                } else {
                    quiet(back, action: blocker.goBack)
                }
            }
        }.buttonStyle(.plain)
        // Escape always leaves, whichever actions are showing.
        .background { Button("", action: blocker.goBack).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true).disabled(breath != nil) }
    }
    private var back: String {
        if blocker.siteBrowser != nil { return rhythmText("Abrir una pestaña nueva", "Open a new tab") }
        return task.isEmpty ? rhythmText("Volver a mi sesión", "Back to my session") : rhythmText("Volver a mi tarea", "Back to my task")
    }
    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.body).foregroundStyle(AtempoTheme.muted).lineLimit(1).frame(minHeight: 44).contentShape(Rectangle())
        }
    }

    private func breathe() {
        guard breath == nil else { return }
        breath = Date()
    }
    private func finishBreath() {
        guard breath != nil, open else { return }
        breathed = true
        withAnimation(.easeInOut(duration: reduceMotion ? 0.5 : 1.6), completionCriteria: .logicallyComplete) { open = false } completion: {
            breath = nil
            headingFocused = true
        }
    }
}

/// The hiker stands still while the app is paused, at the same height as in the timer.
private struct Landscape: View {
    let progress: Double
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let x = AscentTrail.start + progress * (AscentTrail.summit - AscentTrail.start)
            let height = min(size.height * 0.17, 62)
            MountainBackdrop()
            Hiker(elapsed: 0, walking: false, x: x, terrainSize: size)
                .frame(width: height, height: height * 1.2)
                .position(x: size.width * x, y: size.height * AscentTrail.altitudeY(x) - height * 0.5)
        }
    }
}
