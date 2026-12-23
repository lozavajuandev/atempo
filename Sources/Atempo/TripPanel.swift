import AppKit
import AtempoCore
import SwiftUI

/// Where the trail runs across the menu panel. The mountain reaches both edges.
enum TripMap {
    static let size = CGSize(width: 360, height: 262)
    static let land = CGRect(x: -28, y: 66, width: 388, height: 200)
    static let hiker = 54.0
    /// The flag stands a step past the summit, so the walker can arrive beside it.
    static let flag = 0.872

    static func trail(_ progress: Double) -> Double { AscentTrail.start + progress * (AscentTrail.summit - AscentTrail.start) }
    static func point(_ x: Double) -> CGPoint {
        CGPoint(x: land.minX + land.width * x, y: land.minY + land.height * AscentTrail.altitudeY(x))
    }
    /// How far along the trail the pointer is, or nil when it is up in the sky or past the ends.
    static func progress(at location: CGPoint) -> Double? {
        let x = (location.x - land.minX) / land.width
        let part = (x - AscentTrail.start) / (AscentTrail.summit - AscentTrail.start)
        guard (-0.03...1.03).contains(part), abs(location.y - point(x).y) < 44 else { return nil }
        return min(1, max(0, part))
    }
    /// Pulling the flag up or away adds five minutes at a time. Pushing it back takes them away.
    static func minutes(pulled translation: CGSize) -> Int {
        let pull = translation.width - translation.height
        return min(60, max(-60, Int((pull / 11).rounded(.towardZero)) * 5))
    }
    /// The pole gives way less and less.
    static func stretch(_ minutes: Int) -> Double { 30 * Double(minutes) / (Double(abs(minutes)) + 30) }
}

/// The menu panel is the walker's trip. The trail is the progress, the flag is the arrival
/// and the walker himself rests or goes on with a click.
struct TripPanel: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            TripScene()
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 8) {
                    TripActions()
                    if model.breath == nil, model.timer.absence == nil { LeaveButton(reason: model.leaving) }
                }
                if choosesLength {
                    SessionLengthControl(minutes: Binding(get: { model.preferences.timerConfiguration.focus.minutes }, set: model.setFocus)).font(.callout)
                }
                if model.timer.phase == .ready, model.breath == nil, model.timer.absence == nil, !model.preferences.profiles.isEmpty { ProfileSelectionView(compact: true) }
                if model.timer.absence == nil { BlockingLine(compact: true) }
            }.padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 18)
            if model.preferences.work.enabled { WorkTrip { open(.today) } }
            day
            bar
        }
        .frame(width: TripMap.size.width)
        // MenuBarExtra proposes a compressed height. Let the complete stack size its panel.
        .fixedSize(horizontal: false, vertical: true)
        .background(AtempoTheme.paper).foregroundStyle(AtempoTheme.ink)
    }

    private var choosesLength: Bool { model.timer.phase == .ready && model.timer.nextKind == .focus && model.breath == nil && model.timer.absence == nil }

    private var day: some View {
        let count = model.today.completedPomodoros
        return HStack(spacing: 12) {
            Text(rhythmText("\(focusTime(model.today.focusSeconds.minutes)) de foco hoy · \(count) \(count == 1 ? "sesión" : "sesiones")",
                            "\(focusTime(model.today.focusSeconds.minutes)) of focus today · \(count) \(count == 1 ? "session" : "sessions")"))
                .monospacedDigit().foregroundStyle(AtempoTheme.muted).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            Button { model.changePreferences { $0.trackingEnabled.toggle() } } label: {
                Label(model.preferences.trackingEnabled ? rhythmText("Pausar registro", "Pause tracking") : rhythmText("Reanudar registro", "Resume tracking"),
                      systemImage: "shoeprints.fill")
                    .foregroundStyle(model.preferences.trackingEnabled ? AtempoTheme.accent : AtempoTheme.muted)
                    .frame(minHeight: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(model.preview).fixedSize()
            .help(rhythmText("Tus huellas en el sendero son el tiempo de apps que se registra en este Mac",
                             "The footprints on the trail stand for the app time recorded on this Mac"))
        }
        .font(.caption).padding(.horizontal, 20).padding(.bottom, 10)
    }

    private var bar: some View {
        HStack(spacing: 0) {
            place(rhythmText("Hoy", "Today"), "sun.horizon") { open(.today) }
            place(rhythmText("Informes", "Reports"), "chart.bar.fill") { open(.reports) }
            place(rhythmText("Ajustes", "Settings"), "gearshape") { open(.settings) }
            place(rhythmText("Salir", "Quit"), "power") { NSApplication.shared.terminate(nil) }
                .help(rhythmText("Salir de Sielio Focus", "Quit Sielio Focus"))
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(AtempoTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AtempoTheme.line).frame(height: 1) }
    }
    private func place(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 15)).frame(height: 18)
                Text(title).font(.caption)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(TripPlaceStyle())
    }
    private func open(_ destination: Destination) {
        model.destination = destination
        openWindow(id: "dashboard"); NSApplication.shared.activate(ignoringOtherApps: true)
    }
}

/// The controls share the whole width, with the main one always in the same place.
private struct TripActions: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            if model.timer.absence != nil {
                action(rhythmText("Ya volví", "I’m back"), "figure.walk", main: true) { model.comeBack() }
                action("+15 min") { model.extendAbsence(minutes: 15) }
                    .accessibilityLabel(rhythmText("Quince minutos más", "Fifteen more minutes"))
            } else if model.breath != nil {
                action(rhythmText("Empezar ya", "Start now"), "play.fill", main: true, model.startFocus)
                action(rhythmText("Cancelar", "Cancel")) { model.cancelBreath() }
            } else if model.timer.phase == .ready {
                if model.timer.nextKind == .focus {
                    action(rhythmText("Empezar foco", "Start focus"), "play.fill", main: true, model.start)
                } else {
                    action(rhythmText("Descansar", "Take the break"), "play.fill", main: true, model.start)
                    action(rhythmText("Mejor foco", "Focus instead")) { model.startFocus() }
                }
            } else {
                if model.timer.phase == .running { action(rhythmText("Pausa", "Pause"), "pause.fill", main: true, model.pause) }
                else { action(rhythmText("Seguir", "Resume"), "play.fill", main: true, model.resume) }
                if model.timer.session?.kind == .focus, model.timer.session?.isOpen == false {
                    action("+5 min") { model.extendFocus(minutes: 5) }
                        .accessibilityLabel(rhythmText("Cinco minutos más de foco", "Five more minutes of focus"))
                }
                action(rhythmText("Terminar", model.timer.session?.isOpen == true ? "Finish" : "End early")) { model.end() }
            }
        }
    }
    private func action(_ title: String, _ symbol: String? = nil, main: Bool = false, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 7) {
                if let symbol { Image(systemName: symbol).font(.system(size: 11)).accessibilityHidden(true) }
                Text(title).monospacedDigit().lineLimit(1)
            }.frame(maxWidth: main ? .infinity : nil)
        }.buttonStyle(TripActionStyle(main: main))
    }
}

/// The words and the mark of each way to leave.
extension Absence.Reason {
    var symbol: String { self == .lunch ? "fork.knife" : "figure.walk.departure" }
    var action: String { self == .lunch ? rhythmText("Me voy a almorzar", "Going to lunch") : rhythmText("Ponerme AFK", "Go AFK") }
    var greeting: String { self == .lunch ? rhythmText("Buen provecho", "Enjoy your lunch") : rhythmText("Tómate tu tiempo", "Take your time") }
    var minutes: WritableKeyPath<Preferences, Int> { self == .lunch ? \.lunchMinutes : \.afkMinutes }
}
extension Absence {
    var spoken: String {
        reason == .lunch ? rhythmText("Almuerzo hasta las \(back.trip)", "At lunch until \(back.trip)") : rhythmText("AFK hasta las \(back.trip)", "AFK until \(back.trip)")
    }
}

/// One click to leave. The time beside it is remembered for the next one.
private struct LeaveButton: View {
    let reason: Absence.Reason
    @EnvironmentObject private var model: AppModel
    @State private var hovered = false
    private var minutes: Int { model.preferences[keyPath: reason.minutes] }
    private var length: String { reason == .lunch ? rhythmText("Duración del almuerzo", "Lunch length") : rhythmText("Tiempo AFK", "Time AFK") }

    var body: some View {
        HStack(spacing: 0) {
            Button { model.leave(reason) } label: {
                HStack(spacing: 8) {
                    Image(systemName: reason.symbol).font(.system(size: 12)).frame(width: 14).accessibilityHidden(true)
                    Text(reason.action)
                    Spacer(minLength: 0)
                }.padding(.leading, 14).frame(height: 38).contentShape(Rectangle())
            }
            .buttonStyle(.plain).onHover { hovered = $0 }
            .help(rhythmText("Tu sesión espera y nada se registra hasta que vuelvas", "Your session waits and nothing is recorded until you’re back"))
            Rectangle().fill(AtempoTheme.muted.opacity(0.25)).frame(width: 1, height: 16)
            Menu {
                Picker(length, selection: Binding(get: { minutes }, set: { minutes in model.changePreferences { $0[keyPath: reason.minutes] = minutes } })) {
                    ForEach(reason.choices, id: \.self) { Text(focusTime($0)).tag($0) }
                }.pickerStyle(.inline).labelsHidden()
                // Stepping out in the morning should not use up the day's lunch.
                if reason == .lunch {
                    Divider()
                    Button("\(Absence.Reason.afk.action) · \(focusTime(model.preferences.afkMinutes))") { model.leave(.afk) }
                }
            } label: {
                Text(focusTime(minutes)).monospacedDigit()
            }
            .menuStyle(.borderlessButton).fixedSize().padding(.horizontal, 12)
            .accessibilityLabel(length).accessibilityValue(focusTime(minutes))
        }
        .font(.system(size: 13, weight: .medium)).foregroundStyle(AtempoTheme.ink)
        .background(hovered ? AtempoTheme.line : AtempoTheme.surface, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

struct TripActionStyle: ButtonStyle {
    let main: Bool
    var height = 38.0
    func makeBody(configuration: Configuration) -> some View { Face(main: main, height: height, configuration: configuration) }
    private struct Face: View {
        let main: Bool
        let height: Double
        let configuration: Configuration
        @State private var hovered = false
        var body: some View {
            configuration.label.font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 14).frame(height: height)
                .foregroundStyle(main ? AtempoTheme.onAccent : AtempoTheme.ink)
                .background(main ? AtempoTheme.ink.opacity(configuration.isPressed ? 0.76 : hovered ? 0.88 : 1)
                                 : configuration.isPressed || hovered ? AtempoTheme.line : AtempoTheme.surface,
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(Rectangle()).onHover { hovered = $0 }
        }
    }
}

private struct TripPlaceStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }
    private struct Face: View {
        let configuration: Configuration
        @State private var hovered = false
        var body: some View {
            configuration.label.foregroundStyle(hovered ? AtempoTheme.ink : AtempoTheme.muted).padding(.vertical, 6)
                .background(AtempoTheme.line.opacity(configuration.isPressed ? 1 : hovered ? 0.6 : 0), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(Rectangle()).onHover { hovered = $0 }
        }
    }
}

// MARK: - The trail

private struct TripScene: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the pointer is on the trail.
    @State private var pointed: Double?
    /// Minutes the flag has been pulled, before letting go.
    @State private var pulled = 0
    /// How far the pole has given way. It springs back on its own, apart from the numbers.
    @State private var bend = 0.0
    /// Added minutes make the climb longer. He eases to his new place instead of jumping.
    @State private var shift = 0.0
    @State private var onScreen = true

    private var timer: PomodoroEngine { model.timer }
    private var kind: SessionKind { timer.session?.kind ?? timer.nextKind }
    private var absence: Absence? { timer.absence }
    private var resting: Bool { kind != .focus && timer.phase != .ready && absence == nil }
    private var length: TimeInterval { timer.planned(model.preferences.timerConfiguration) }
    /// Nil without a limit. During a pause it is the arrival by going on right now.
    private var arrival: Date? {
        guard kind == .focus, absence == nil, let left = model.remaining else { return nil }
        return Date().addingTimeInterval(left + Double(pulled * 60))
    }

    var body: some View {
        let progress = resting ? 0 : AscentTrail.progress(timer, at: model.monotonic) + shift
        ZStack(alignment: .topLeading) {
            MountainBackdrop().frame(width: TripMap.land.width, height: TripMap.land.height)
                .offset(x: TripMap.land.minX, y: TripMap.land.minY).accessibilityHidden(true)
            if resting { moon } else {
                TripTrail(progress: progress, prints: model.preferences.trackingEnabled ? 1 : 0, open: length == 0)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: model.preferences.trackingEnabled)
            }
            words
            if model.breath == nil {
                // Before a break he is still standing beside the flag he reached.
                if let arrival { flag(arrival) } else if absence != nil && length > 0 || timer.phase == .ready && kind != .focus { TripFlag(foot: TripMap.point(TripMap.flag), height: 40, wind: 0, live: false) }
            }
            if absence?.reason == .lunch {
                TripFire(progress: progress, live: onScreen && !reduceMotion).transition(.opacity)
            }
            TripWalker(timer: timer, rest: resting, seated: resting || timer.phase == .paused || absence != nil ? 1 : 0, pace: timer.phase == .running && !resting ? 1 : 0,
                       shift: shift, live: onScreen && !reduceMotion)
                .animation(reduceMotion ? nil : .smooth(duration: 1.1), value: timer.phase).animation(reduceMotion ? nil : .smooth(duration: 1.1), value: absence == nil)
            if !resting, absence == nil {
                walkerButton(progress)
                if let pointed { TripMarker(progress: pointed, walker: progress, moment: moment(at: pointed), now: Date()) }
            }
        }
        .frame(width: TripMap.size.width, height: TripMap.size.height, alignment: .topLeading)
        .clipped().contentShape(Rectangle()).animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: absence == nil)
        .onContinuousHover { phase in
            guard case .active(let location) = phase, !resting, absence == nil, model.breath == nil, pulled == 0 else { pointed = nil; return }
            pointed = TripMap.progress(at: location)
        }
        .background(OnScreen { onScreen = $0 })
    }

    // MARK: Sky

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                heading
                Spacer(minLength: 0)
                if absence == nil, timer.rounds > 0 || timer.phase == .ready && model.preferences.timerConfiguration.rounds > 0 { stage }
            }
            if let breath = model.breath {
                BreathCue(start: breath, height: 70, font: AtempoTheme.heading(21), alignment: .leading).padding(.top, 2)
            } else {
                Text(clock).font(.system(size: 62, weight: .light)).monospacedDigit().tracking(-2.4)
                    .lineLimit(1).minimumScaleFactor(0.6).contentTransition(reduceMotion ? .identity : .numericText())
                    // With hours it would reach over his hat.
                    .frame(width: clock.count > 5 ? 156 : 186, height: 74, alignment: .leading).padding(.top, 2)
                    .accessibilityLabel(spoken)
                Text(state).font(.subheadline).foregroundStyle(AtempoTheme.muted).contentTransition(.opacity)
                    .padding(.top, -3)
            }
            Spacer(minLength: 0)
            if let absence {
                let away = focusTime(absence.away(at: Date()).minutes)
                Text(absence.reason == .lunch ? rhythmText("\(away) de almuerzo", "\(away) of lunch") : "\(away) AFK")
                    .font(.caption).monospacedDigit().foregroundStyle(AtempoTheme.muted)
            } else if timer.phase != .ready, model.breath == nil, timer.elapsed(at: model.monotonic) >= 60 {
                let walked = focusTime(timer.elapsed(at: model.monotonic).minutes)
                Text(resting ? rhythmText("\(walked) de descanso", "\(walked) of rest") : rhythmText("\(walked) andados", "\(walked) walked"))
                    .font(.caption).monospacedDigit().foregroundStyle(AtempoTheme.muted)
            }
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 6)
        .frame(width: TripMap.size.width, height: TripMap.size.height, alignment: .topLeading)
    }
    @ViewBuilder private var heading: some View {
        if model.preferences.taskEnabled, timer.phase == .ready, kind == .focus, model.breath == nil, absence == nil {
            TextField(rhythmText("¿Qué vas a hacer?", "What will you work on?"), text: $model.task)
                .textFieldStyle(.plain).font(AtempoTheme.heading(18)).padding(.bottom, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(AtempoTheme.line).frame(height: 1) }
                .onSubmit { model.startFocus() }
        } else {
            Text(title).font(AtempoTheme.heading(18)).lineLimit(1).minimumScaleFactor(0.85).truncationMode(.tail).help(title).accessibilityAddTraits(.isHeader)
        }
    }
    private var title: String {
        if let absence { return absence.reason.greeting }
        if kind != .focus { return kind == .longBreak ? rhythmText("Descanso largo", "Long break") : rhythmText("Descanso corto", "Short break") }
        if model.preferences.taskEnabled, !model.task.isEmpty { return model.task }
        let profile = timer.session == nil ? model.preferences.selectedProfile : timer.session?.profile
        return profile?.name ?? rhythmText("Foco", "Focus")
    }
    private var stage: some View {
        let rounds = timer.phase == .ready ? model.preferences.timerConfiguration.rounds : timer.rounds
        return HStack(spacing: 8) {
            CycleDots(done: timer.round, rounds: rounds, current: kind == .focus)
            if kind == .focus {
                Text(rhythmText("\(min(timer.round + 1, rounds)) de \(rounds)", "\(min(timer.round + 1, rounds)) of \(rounds)"))
                    .font(.caption).monospacedDigit().foregroundStyle(AtempoTheme.muted).accessibilityHidden(true)
            }
        }.fixedSize()
    }
    private var clock: String {
        if let absence { return absence.back.trip }
        guard let left = model.remaining else { return model.timerLabel }
        return ceil(left + Double(pulled * 60)).clock
    }
    private var state: String {
        if let absence { return absence.isOver(at: Date()) ? rhythmText("¿ya volviste?", "are you back?") : rhythmText("hora de volver", "back by then") }
        switch (timer.phase, kind) {
        case (.paused, _): return rhythmText("en pausa", "paused")
        case (.ready, .focus): return rhythmText("listo para salir", "ready to go")
        case (.ready, _): return rhythmText("cuando quieras", "whenever you like")
        case (.running, .focus): return length == 0 ? rhythmText("andando, sin límite", "walking, no limit") : rhythmText("para la cima", "to the summit")
        case (.running, _):
            let end = Date().addingTimeInterval(model.remaining ?? 0)
            return rhythmText("sigues a las \(end.trip)", "back at \(end.trip)")
        }
    }
    private var spoken: String {
        if let absence { return absence.spoken }
        guard let left = model.remaining else {
            let minutes = timer.elapsed(at: model.monotonic).minutes
            return rhythmText("\(minutes) minutos de foco, sin límite", "\(minutes) minutes of focus, no limit")
        }
        let minutes = Int(ceil(left / 60))
        return rhythmText("\(title), quedan \(minutes) minutos", "\(title), \(minutes) minutes remaining")
    }

    private var moon: some View {
        let part = length > 0 ? min(1, timer.elapsed(at: model.monotonic) / length) : 0
        return MoonDust(fullness: part, loose: 1).frame(width: 58 * MoonDust.reach, height: 58 * MoonDust.reach)
            .position(x: 282, y: 84).accessibilityHidden(true)
    }

    // MARK: Things to touch

    private func moment(at progress: Double) -> Date {
        let elapsed = AscentTrail.elapsed(at: progress, planned: length), now = Date()
        guard let session = timer.snapshot(at: now, monotonic: model.monotonic).session else { return now.addingTimeInterval(elapsed) }
        return session.moment(at: elapsed, now: now)
    }

    private func walkerButton(_ progress: Double) -> some View {
        let feet = TripMap.point(TripMap.trail(progress)), active = timer.phase != .ready
        return Color.clear.frame(width: 36, height: 62).contentShape(Rectangle())
            .onTapGesture { if timer.phase == .running { model.pause() } else if active { model.resume() } }
            .onHover { inside in if active { (inside ? NSCursor.pointingHand : .arrow).set() } }
            .help(timer.phase == .running ? rhythmText("Sentarse un momento", "Sit down for a moment") : rhythmText("Seguir caminando", "Walk on"))
            .position(x: feet.x, y: feet.y - 26).allowsHitTesting(active)
            // The Pause button says the same thing.
            .accessibilityHidden(true)
    }

    private func flag(_ arrival: Date) -> some View {
        let foot = TripMap.point(TripMap.flag), height = 40 + bend
        let covered = (pointed ?? 0) > 0.78
        return ZStack(alignment: .topLeading) {
            TripFlag(foot: foot, height: height, wind: timer.phase == .running ? 1 : 0, live: onScreen && !reduceMotion)
                .animation(reduceMotion ? nil : .smooth(duration: 1.1), value: timer.phase)
            // It reads away from the pole, so he can arrive without standing in front of it.
            VStack(alignment: .leading, spacing: 1) {
                if pulled != 0 {
                    Text(pulled > 0 ? "+\(pulled) min" : "−\(-pulled) min").font(.caption.weight(.semibold)).foregroundStyle(AtempoTheme.accent)
                }
                Text(arrival.trip).font(.system(size: 13, weight: .medium)).contentTransition(reduceMotion ? .identity : .numericText())
            }
            .monospacedDigit().fixedSize().opacity(covered ? 0 : 1).animation(.easeOut(duration: 0.15), value: covered)
            .frame(width: 60, height: 34, alignment: .bottomLeading).position(x: foot.x + 28, y: foot.y - height - 21)
            Color.clear.frame(width: 56, height: height + 30).contentShape(Rectangle())
                .position(x: foot.x + 4, y: foot.y - height / 2 - 6)
                .onHover { inside in (inside ? NSCursor.openHand : .arrow).set() }
                .gesture(pull)
                .help(timer.phase == .ready ? rhythmText("Tira de la bandera para cambiar la duración", "Pull the flag to change the length")
                                            : rhythmText("Tira de la bandera para caminar más", "Pull the flag to walk for longer"))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rhythmText("Llegada", "Arrival")).accessibilityValue(arrival.trip)
        .accessibilityAdjustableAction { direction in
            if direction == .increment { commit(5) } else if timer.phase == .ready { commit(-5) }
        }
    }
    private var pull: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { drag in
            NSCursor.closedHand.set()
            pointed = nil
            let wanted = allowed(TripMap.minutes(pulled: drag.translation))
            guard wanted != pulled else { return }
            // One tick under the finger for every five minutes.
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { pulled = wanted; bend = TripMap.stretch(wanted) }
        }.onEnded { _ in
            NSCursor.openHand.set()
            commit(pulled)
        }
    }
    /// A session on its way only gets longer. One that has not started keeps between five minutes and three hours.
    private func allowed(_ minutes: Int) -> Int {
        guard timer.phase == .ready else { return max(0, minutes) }
        let now = length.minutes
        return min(FocusRhythm.range.upperBound, max(FocusRhythm.range.lowerBound, now + minutes)) - now
    }
    private func commit(_ minutes: Int) {
        let change = allowed(minutes), before = AscentTrail.progress(timer, at: model.monotonic)
        guard change != 0 else { pulled = 0; return }
        if timer.phase == .ready { model.setFocus(minutes: length.minutes + change) } else { model.extendFocus(minutes: change) }
        if !reduceMotion { shift = before - AscentTrail.progress(model.timer, at: model.monotonic) }
        // The clock already shows the new time, so only the pole moves.
        pulled = 0
        withAnimation(reduceMotion ? nil : .bouncy(duration: 0.45, extraBounce: 0.12)) { bend = 0 }
        DispatchQueue.main.async { withAnimation(.smooth(duration: 0.9)) { shift = 0 } }
    }
}

/// Behind him, his footprints, or a plain line when nothing is being recorded. Ahead, the way that is left.
private struct TripTrail: View, Animatable {
    var progress: Double
    var prints: Double
    let open: Bool
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(progress, prints) }
        set { progress = newValue.first; prints = newValue.second }
    }

    var body: some View {
        Canvas { context, _ in
            let here = TripMap.trail(progress)
            for (index, x) in stride(from: 0.15, to: AscentTrail.summit + 0.03, by: 0.0165).enumerated() {
                let spot = TripMap.point(x), next = TripMap.point(x + 0.01)
                var mark = context
                mark.translateBy(x: spot.x, y: spot.y + (index.isMultiple(of: 2) ? 4.6 : 7.8))
                mark.rotate(by: .radians(atan2(next.y - spot.y, next.x - spot.x)))
                if x < here - 0.022 {
                    // Boot prints: a sole and a heel.
                    let sole = Path(ellipseIn: CGRect(x: -1.4, y: -1.35, width: 4.6, height: 2.7)), heel = Path(ellipseIn: CGRect(x: -3.7, y: -1.05, width: 2, height: 2.1))
                    let halo = Path(ellipseIn: CGRect(x: -5, y: -2.6, width: 9.6, height: 5.2))
                    mark.fill(halo, with: .color(AtempoTheme.paper.opacity(0.85 * prints)))
                    mark.fill(sole, with: .color(AtempoTheme.accent.opacity(prints)))
                    mark.fill(heel, with: .color(AtempoTheme.accent.opacity(prints)))
                    let dash = Path(ellipseIn: CGRect(x: -1.5, y: -1.5, width: 3, height: 3))
                    mark.fill(dash, with: .color(AtempoTheme.accent.opacity(1 - prints)))
                } else if x > here + 0.02 {
                    // Without a limit the trail disappears into the distance.
                    let far = open ? max(0, 1 - (x - here) / 0.24) : 1
                    mark.fill(Path(ellipseIn: CGRect(x: -2.2, y: -2.2, width: 4.4, height: 4.4)), with: .color(AtempoTheme.paper.opacity(0.9 * far)))
                    mark.fill(Path(ellipseIn: CGRect(x: -1.1, y: -1.1, width: 2.2, height: 2.2)), with: .color(AtempoTheme.ink.opacity(0.62 * far)))
                }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// He walks, sits down on his stone during a pause and gets up again.
private struct TripWalker: View, Animatable {
    let timer: PomodoroEngine
    let rest: Bool
    var seated: Double
    var pace: Double
    var shift: Double
    let live: Bool
    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(seated, AnimatablePair(pace, shift)) }
        set { seated = newValue.first; pace = newValue.second.first; shift = newValue.second.second }
    }

    var body: some View {
        // Resting he only breathes, and waiting to leave he does not move at all.
        TimelineView(.animation(minimumInterval: pace > 0 ? 1 / 15 : 1 / 8, paused: !live || pace == 0 && seated == 0)) { _ in
            let uptime = ProcessInfo.processInfo.systemUptime
            let x = rest ? RestWalk.stop : TripMap.trail(AscentTrail.progress(timer, at: uptime) + shift)
            let feet = TripMap.point(x), side = TripMap.hiker
            ZStack(alignment: .topLeading) {
                RestStone(x: x, terrainSize: TripMap.land.size).frame(width: side, height: side * 1.4)
                    .position(x: feet.x, y: feet.y - side * 0.4).opacity(min(1, seated * 1.6))
                Hiker(elapsed: live ? uptime.truncatingRemainder(dividingBy: 2500) : 0, walking: false, x: x, terrainSize: TripMap.land.size,
                      pace: live ? pace : 0, seated: seated)
                    .frame(width: side, height: side * 1.2).position(x: feet.x, y: feet.y - side * 0.5)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// He lights it in front of him, or behind him when the summit is too close.
private struct TripFire: View {
    let progress: Double
    let live: Bool

    var body: some View {
        let here = TripMap.trail(progress), reach = Campfire.distance / 100 * TripMap.hiker / TripMap.land.width
        let x = here > 0.76 ? here - reach * 1.35 : here + reach, spot = TripMap.point(x), side = TripMap.hiker / 2
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !live)) { _ in
            Campfire(x: x, terrainSize: TripMap.land.size, time: live ? ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy: 2500) : 0)
        }.frame(width: side, height: side).position(x: spot.x, y: spot.y - side * 0.3)
    }
}

/// It flies while he walks and hangs while he rests.
private struct TripFlag: View, Animatable {
    let foot: CGPoint
    var height: Double
    var wind: Double
    let live: Bool
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(height, wind) }
        set { height = newValue.first; wind = newValue.second }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !live || wind == 0)) { _ in
            let time = live ? ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy: 2500) : 0
            Canvas { context, _ in
                let top = CGPoint(x: foot.x, y: foot.y - height)
                var pole = Path()
                pole.move(to: CGPoint(x: foot.x, y: foot.y + 2)); pole.addLine(to: top)
                context.stroke(pole, with: .color(AtempoTheme.ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                // The loose end drops when there is no wind.
                func edge(_ part: Double, _ y: Double) -> CGPoint {
                    let wave = 1.9 * part * sin(time * 3.4 - part * 4.2) * wind
                    return CGPoint(x: top.x + part * (9 + 13 * wind), y: top.y + 1 + y * (1 - 0.18 * part) + wave + part * 9 * (1 - wind))
                }
                var cloth = Path()
                cloth.move(to: edge(0, 0))
                for step in 1...10 { cloth.addLine(to: edge(Double(step) / 10, 0)) }
                for step in stride(from: 10, through: 0, by: -1) { cloth.addLine(to: edge(Double(step) / 10, 13)) }
                cloth.closeSubpath()
                context.fill(cloth, with: .color(AtempoTheme.accent))
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// The time of day at any point of the trail.
private struct TripMarker: View {
    let progress: Double
    let walker: Double
    let moment: Date
    let now: Date

    var body: some View {
        let spot = TripMap.point(TripMap.trail(progress)), gap = Int((abs(moment.timeIntervalSince(now)) / 60).rounded())
        let close = abs(progress - walker) * (AscentTrail.summit - AscentTrail.start) * TripMap.land.width < 46
        ZStack(alignment: .topLeading) {
            Circle().fill(AtempoTheme.paper).frame(width: 13, height: 13)
                .overlay(Circle().fill(AtempoTheme.accent).frame(width: 7, height: 7)).position(x: spot.x, y: spot.y + 6)
            VStack(spacing: 0) {
                Text(moment.trip).font(.system(size: 13, weight: .medium))
                Text(gap == 0 ? rhythmText("ahora", "now") : moment < now ? rhythmText("hace \(focusTime(gap))", "\(focusTime(gap)) ago") : rhythmText("en \(focusTime(gap))", "in \(focusTime(gap))"))
                    .font(.caption).foregroundStyle(AtempoTheme.muted)
            }
            .monospacedDigit().fixedSize().padding(.horizontal, 8).padding(.vertical, 4)
            .background(AtempoTheme.paper.opacity(0.94), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(AtempoTheme.line))
            // Above his hat when they meet.
            .position(x: min(TripMap.size.width - 46, max(46, spot.x)), y: spot.y - (close ? 78 : 30))
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

extension Date {
    /// Hours and minutes as this Mac writes them, for times that are only hours away.
    var trip: String { formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()) }
}

/// A closed panel keeps its views alive. Nothing should move while nobody can see it.
private struct OnScreen: NSViewRepresentable {
    let changed: @MainActor (Bool) -> Void
    func makeNSView(context: Context) -> Watcher { Watcher(changed) }
    func updateNSView(_ view: Watcher, context: Context) { view.changed = changed }
    final class Watcher: NSView {
        var changed: @MainActor (Bool) -> Void
        private var observation: NSKeyValueObservation?
        init(_ changed: @escaping @MainActor (Bool) -> Void) { self.changed = changed; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observation = window?.observe(\.isVisible, options: .initial) { [weak self] _, _ in
                // After the change, never in the middle of a view update.
                DispatchQueue.main.async { self?.report() }
            }
        }
        private func report() { if let window { changed(window.isVisible) } }
    }
}
