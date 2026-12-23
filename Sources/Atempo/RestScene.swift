import AtempoCore
import SwiftUI

/// The hiker's way in: he walks from the edge of the mountain, stops and sits down.
enum RestWalk {
    static let start = 0.035
    static let stop = 0.335
    /// Hiker width over landscape width.
    static let scale = 0.086
    static let duration = 7.4
    private static let slowing = 1.0

    /// Position on the trail. Steps follow the distance, so the feet never slide.
    static func x(at time: TimeInterval) -> Double {
        let speed = (stop - start) / (duration - slowing / 2), left = max(0, duration - time)
        return left > slowing ? start + speed * max(0, time) : stop - speed * left * left / (2 * slowing)
    }
    static func pace(at time: TimeInterval) -> Double { min(1, max(0, (duration - time) / slowing)) }
    static func steps(at time: TimeInterval) -> Double { (x(at: time) - start) / (HikerPose.distance / 100 * scale) * HikerPose.cycle }
    static func seated(at time: TimeInterval) -> Double { smooth((time - duration - 0.3) / 1.7) }
    static func smooth(_ value: Double) -> Double {
        let v = min(1, max(0, value))
        return v * v * (3 - 2 * v)
    }
}

/// What someone sees when focus ends: the hiker arrives, asks for a rest and sits down until it is over.
struct RestScene: View {
    /// When the screen was covered. Every display follows the same walk.
    let began: Date
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var headingFocused: Bool
    @State private var spoken = false
    /// Keys someone was still pressing when the screen changed do nothing.
    @State private var armed = false
    /// When he last stood up or sat back down.
    @State private var turned: Date?
    /// The last thing on screen. It stays while the display fades back to the work underneath.
    @State private var held = Shown()
    /// Once he sits or stands still he only breathes, which needs far fewer frames.
    @State private var settled = false

    var body: some View {
        GeometryReader { proxy in
            let ground = Self.ground(in: proxy.size)
            let shoulder = ground.minY + ground.height * AscentTrail.altitudeY(RestWalk.stop) - ground.width * RestWalk.scale
            // The words stay close to whoever says them, even on a vertical display.
            let room = min(640, max(280, shoulder - proxy.size.height * 0.08 - 30)), top = shoulder - 30 - room
            ZStack(alignment: .topLeading) {
                MountainBackdrop().frame(width: ground.width, height: ground.height).position(x: ground.midX, y: ground.midY)
                moon(in: proxy.size, ground, top: top)
                hiker(ground)
                words(height: proxy.size.height)
                    .frame(width: min(ground.width * 0.46, 620), height: room, alignment: .leading)
                    .offset(x: ground.minX + ground.width * 0.085, y: top)
                    .opacity(spoken ? 1 : 0).offset(y: spoken || reduceMotion ? 0 : 10)
            }
        }
        .foregroundStyle(AtempoTheme.ink).background(AtempoTheme.paper).ignoresSafeArea()
        .tint(AtempoTheme.accent)
        .background { keys }
        .onAppear {
            let delay = max(0, 1.1 - Date().timeIntervalSince(began))
            withAnimation(.easeOut(duration: reduceMotion ? 0.4 : 1.1).delay(delay)) { spoken = true }
        }
        .onChange(of: ready, initial: true) {
            if ready || turned != nil { turned = Date() }
            headingFocused = true
        }
        .task(id: ready) {
            armed = false
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { armed = true }
        }
        .onChange(of: model.now, initial: true) { hold() }
        .onChange(of: model.rest) { hold() }
        .onChange(of: model.breath) { hold() }
        .task(id: ready) {
            settled = false
            try? await Task.sleep(for: .seconds(ready ? 1.8 : max(0, RestWalk.duration + 2.6 - Date().timeIntervalSince(began))))
            if !Task.isCancelled { settled = true }
        }
    }

    /// The mountain reaches both edges on a laptop and keeps its shape on a wide or a vertical display.
    static func ground(in size: CGSize) -> CGRect {
        let width = min(size.width, size.height * 1.9), height = min(size.height * 0.72, width * 0.5)
        return CGRect(x: (size.width - width) / 2, y: size.height - height + height * 0.03, width: width, height: height)
    }

    // MARK: State

    private struct Shown {
        var stage = AppModel.RestStage.resting
        var breath: Date?
        var kind = SessionKind.shortBreak
        var start = Date()
        var planned: TimeInterval = 0
        var round = 0, rounds = 0, count = 0
        var postpones = false
        var absence: Absence?
        /// A focus session waits for the person to come back.
        var paused = false
        /// What it still needs. Nil without a limit.
        var remaining: TimeInterval?
    }
    /// The next session may already be running when this screen leaves, so nothing here reads the timer after that.
    private var shown: Shown {
        guard let stage = model.rest else { return held }
        let timer = model.timer
        if let absence = timer.absence {
            return Shown(stage: stage, start: absence.start, planned: absence.planned, absence: absence,
                         paused: timer.phase == .paused, remaining: model.remaining)
        }
        guard case .sample(let date) = stage else {
            return Shown(stage: stage, breath: model.breath, kind: timer.session?.kind ?? .shortBreak,
                         start: Date().addingTimeInterval(-timer.elapsed(at: model.monotonic)), planned: timer.session?.target ?? 0,
                         round: timer.round, rounds: timer.rounds, count: timer.completedFocusCount, postpones: model.canPostponeRest,
                         paused: timer.phase == .paused, remaining: model.remaining)
        }
        return Shown(stage: stage, start: date, planned: model.preferences.timerConfiguration.shortBreak)
    }
    private func hold() { if model.rest != nil { held = shown } }

    /// The time away is over by the clock, but nobody has said they are back.
    private var called: Bool { shown.stage == .away && shown.absence?.isOver(at: max(Date(), model.now)) == true }
    private var ready: Bool { shown.stage == .ready || shown.stage == .back || called }
    private var sample: Bool { if case .sample = shown.stage { true } else { false } }
    private var kind: SessionKind { shown.kind }
    private var planned: TimeInterval { shown.planned }
    private var elapsed: TimeInterval { Date().timeIntervalSince(shown.start) }
    private var left: TimeInterval { max(0, planned - elapsed) }

    // MARK: Landscape

    private func moon(in size: CGSize, _ ground: CGRect, top: CGFloat) -> some View {
        let side = min(size.height * 0.2, ground.width * 0.14)
        // A long break needs fewer frames to grow just as smoothly.
        let interval = shown.breath != nil ? 1 / 30 : ready ? 1 / 8 : min(1, max(1 / 12, planned / 900))
        return TimelineView(.animation(minimumInterval: interval, paused: reduceMotion)) { _ in
            // It sways instead of turning, so its light still comes from above after a long break.
            MoonDust(fullness: fullness, loose: 1, time: reduceMotion ? 0 : 40 * sin(Date().timeIntervalSince(began) / 40))
        }
        .frame(width: side * MoonDust.reach, height: side * MoonDust.reach)
        .position(x: ground.minX + ground.width * 0.63, y: size.height > size.width ? top - side * 0.3 : max(size.height * 0.2, side * 0.8))
    }
    /// The moon gathers its light while the person rests, and is full when the break is over.
    private var fullness: Double {
        guard let breath = shown.breath else { return ready ? 1 : planned > 0 ? min(1, elapsed / planned) : 0 }
        if reduceMotion { return 0.5 }
        let time = Date().timeIntervalSince(breath)
        return max(BreathGuide.session.fullness(at: time), 1 - RestWalk.smooth(time / 1.2))
    }

    private func hiker(_ ground: CGRect) -> some View {
        let side = ground.width * RestWalk.scale
        return ZStack(alignment: .topLeading) {
            RestStone(x: RestWalk.stop, terrainSize: ground.size).frame(width: side, height: side * 1.4)
                .position(x: ground.minX + ground.width * RestWalk.stop,
                          y: ground.minY + ground.height * AscentTrail.altitudeY(RestWalk.stop) - side * 0.4)
            if let absence = shown.absence, absence.reason == .lunch { fire(ground, since: absence.start).opacity(ready ? 0 : 1).animation(.easeOut(duration: 1.2), value: ready).transition(.opacity) }
            walker(ground)
        }.animation(.easeOut(duration: 1.2), value: shown.absence == nil).accessibilityHidden(true).allowsHitTesting(false)
    }
    private func fire(_ ground: CGRect, since start: Date) -> some View {
        let side = ground.width * RestWalk.scale, x = RestWalk.stop + Campfire.distance / 100 * RestWalk.scale
        return TimelineView(.animation(minimumInterval: 1 / 15, paused: reduceMotion || ready)) { _ in
            // He sits down first.
            let time = min(Date().timeIntervalSince(began) - RestWalk.duration - 2.2, Date().timeIntervalSince(start) - 0.5)
            Campfire(x: x, terrainSize: ground.size, time: reduceMotion ? 0 : max(0, time), lit: reduceMotion ? 1 : RestWalk.smooth(time / 1.4))
                .opacity(reduceMotion ? 1 : min(1, max(0, time + 0.5)))
        }
        .frame(width: side / 2, height: side / 2)
        .position(x: ground.minX + ground.width * x, y: ground.minY + ground.height * AscentTrail.altitudeY(x) - side * 0.15)
    }
    private func walker(_ ground: CGRect) -> some View {
        TimelineView(.animation(minimumInterval: settled ? 1 / 10 : 1 / 30, paused: reduceMotion)) { _ in
            let time = reduceMotion ? 1000 : Date().timeIntervalSince(began) - 0.4
            let turn = turned.map { reduceMotion ? 1 : RestWalk.smooth(Date().timeIntervalSince($0) / 1.4) } ?? 0
            let risen = turned == nil ? 0 : ready ? turn : 1 - turn
            let x = RestWalk.x(at: time), width = ground.width * RestWalk.scale
            Hiker(elapsed: RestWalk.steps(at: time) + (reduceMotion ? 0 : max(0, time - RestWalk.duration)), walking: false, x: x,
                  terrainSize: ground.size, pace: RestWalk.pace(at: time), seated: RestWalk.seated(at: time) * (1 - risen))
                .frame(width: width, height: width * 1.2)
                // He comes out of the haze at the foot of the mountain.
                .opacity(min(1, max(0, time / 1.4)))
                .position(x: ground.minX + ground.width * x, y: ground.minY + ground.height * AscentTrail.altitudeY(x) - width * 0.5)
        }
    }

    // MARK: Words

    private func words(height: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            if let breath = shown.breath { breathing(breath, height) }
            else if ready { goingOn(height) }
            else if let absence = shown.absence { away(absence, height) }
            else { resting(height) }
        }
        .animation(.easeInOut(duration: 0.7), value: ready).animation(.easeInOut(duration: 0.7), value: shown.absence == nil).animation(.easeInOut(duration: 0.7), value: shown.breath)
    }
    private func size(_ base: CGFloat, _ height: CGFloat) -> CGFloat { base * min(1.25, max(0.72, height / 980)) }
    private func text(_ base: CGFloat, _ height: CGFloat) -> Font { .system(size: base * min(1.25, max(1, height / 980))) }

    private func resting(_ height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Text(name)
                if !sample, shown.rounds > 0 { CycleDots(done: shown.round, rounds: shown.rounds) }
            }.font(text(15, height)).foregroundStyle(AtempoTheme.muted)
            Text(request).font(AtempoTheme.heading(size(58, height))).tracking(-1.2)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
            Text(idea).font(text(18, height)).lineSpacing(4).foregroundStyle(AtempoTheme.muted)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            Text(ceil(left).clock).font(.system(size: size(92, height), weight: .light)).monospacedDigit().tracking(-2.5)
                .padding(.top, size(26, height))
                .accessibilityLabel(rhythmText("Quedan \(Int(ceil(left / 60))) minutos de descanso", "\(Int(ceil(left / 60))) minutes of rest left"))
            HStack(spacing: 28) {
                if sample {
                    quiet(rhythmText("Cerrar el ejemplo", "Close the example"), action: model.hideRest)
                } else {
                    if shown.postpones {
                        quiet(rhythmText("5 min más de foco", "5 more minutes of focus")) { model.postponeRest(minutes: 5) }
                    }
                    quiet(rhythmText("Saltar el descanso", "Skip the break"), action: model.skipRest)
                    if model.workIsOver {
                        quiet("Check out") { model.checkOut() }
                            .help(rhythmText("Tu horario de hoy ya terminó", "Your hours for today are over"))
                    } else if model.leaving == .lunch {
                        quiet(rhythmText("Almorzar", "Lunch")) { model.leave(.lunch) }
                            .help(rhythmText("Este descanso se convierte en tu almuerzo", "This break becomes your lunch"))
                    } else {
                        quiet(Absence.Reason.afk.action) { model.leave(.afk) }
                            .help(rhythmText("Este descanso dura hasta que vuelvas", "This break lasts until you’re back"))
                    }
                    quiet(rhythmText("Ocultar", "Hide"), action: model.hideRest)
                        .help(rhythmText("El descanso sigue en la barra de menú", "The break goes on in the menu bar"))
                }
            }.padding(.top, size(14, height))
        }.buttonStyle(.plain).transition(.opacity)
    }

    private func goingOn(_ height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(over).font(text(15, height)).foregroundStyle(AtempoTheme.muted)
            Text(called ? rhythmText("¿Ya volviste?", "Are you back?") : rhythmText("Cuando quieras, seguimos.", "Ready when you are.")).font(AtempoTheme.heading(size(58, height))).tracking(-1.2)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
            Text(next).font(text(18, height)).lineSpacing(4).foregroundStyle(AtempoTheme.muted)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            HStack(spacing: 26) {
                prominent(shown.paused ? rhythmText("Seguir", "Resume") : rhythmText("Empezar foco", "Start focus"), action: model.goOn)
                if called { more }
                quiet(rhythmText("Ahora no", "Not now"), action: model.hideRest)
            }.padding(.top, size(34, height))
        }.buttonStyle(.plain).transition(.opacity)
    }

    /// A time to be back instead of a countdown: nobody eats well against the clock.
    private func away(_ absence: Absence, _ height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(absence.reason == .lunch ? rhythmText("Almuerzo", "Lunch") : "AFK").font(text(15, height)).foregroundStyle(AtempoTheme.muted)
            Text(absence.reason.greeting + ".").font(AtempoTheme.heading(size(58, height))).tracking(-1.2)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
            Text(shown.paused ? waiting : rhythmText("Nada empieza hasta que vuelvas.", "Nothing starts until you’re back."))
                .font(text(18, height)).lineSpacing(4).foregroundStyle(AtempoTheme.muted)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(absence.back.trip).font(.system(size: size(92, height), weight: .light)).monospacedDigit().tracking(-2.5)
                Text(rhythmText("hora de volver", "back by then")).font(text(18, height)).foregroundStyle(AtempoTheme.muted)
            }.padding(.top, size(26, height)).accessibilityElement(children: .combine)
            HStack(spacing: 26) {
                prominent(rhythmText("Ya volví", "I’m back")) { model.comeBack() }
                more
                quiet(rhythmText("Ocultar", "Hide"), action: model.hideRest)
                    .help(rhythmText("La hora de volver sigue en la barra de menú", "The time to be back stays in the menu bar"))
            }.padding(.top, size(20, height))
        }.buttonStyle(.plain).transition(.opacity)
    }
    private var more: some View { quiet(rhythmText("15 min más", "15 more minutes")) { model.extendAbsence(minutes: 15) } }
    private var waiting: String {
        guard let left = shown.remaining else { return rhythmText("Tu sesión te espera donde la dejaste.", "Your session is waiting where you left it.") }
        let time = focusTime(max(1, Int(ceil(left / 60))))
        return rhythmText("Tu sesión te espera, con \(time) por delante.", "Your session is waiting, with \(time) to go.")
    }

    private func breathing(_ start: Date, _ height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineView(.periodic(from: start, by: 0.25)) { beat in
                BreathWords(phase: BreathGuide.session.phase(at: max(0, beat.date.timeIntervalSince(start))), font: AtempoTheme.heading(size(58, height)))
            }
            HStack(spacing: 26) {
                prominent(rhythmText("Empezar ya", "Start now"), action: model.startFocus)
                quiet(rhythmText("Cancelar", "Cancel"), action: model.cancelBreath)
            }.padding(.top, size(34, height))
        }.buttonStyle(.plain).transition(.opacity)
    }

    private func prominent(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.title3.weight(.medium)).padding(.horizontal, 34).frame(height: 50)
                .foregroundStyle(AtempoTheme.onAccent).background(AtempoTheme.accent, in: Capsule()).contentShape(Capsule())
        }
    }
    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.title3).foregroundStyle(AtempoTheme.muted).lineLimit(1).fixedSize().frame(minHeight: 44).contentShape(Rectangle())
        }
    }

    private var name: String {
        if sample { return rhythmText("Ejemplo", "Example") }
        return kind == .longBreak ? rhythmText("Descanso largo", "Long break") : rhythmText("Descanso corto", "Short break")
    }
    private var request: String {
        let minutes = Int((planned / 60).rounded())
        if minutes <= 1 { return rhythmText("Descansa un minuto.", "Rest for a minute.") }
        return minutes < 60 ? rhythmText("Descansa \(minutes) minutos.", "Rest for \(minutes) minutes.")
            : rhythmText("Descansa \(focusTime(minutes)).", "Rest for \(focusTime(minutes)).")
    }
    /// One small thing to do away from the screen. It changes with each session.
    private var idea: String {
        if kind == .longBreak {
            return rhythmText("Aléjate de la pantalla. Camina, come algo o sal a tomar aire.", "Step away from the screen. Walk, eat something or get some air.")
        }
        let ideas = [
            rhythmText("Mira algo lejano y deja que tus ojos descansen.", "Look at something far away and let your eyes rest."),
            rhythmText("Suelta los hombros y respira despacio.", "Drop your shoulders and breathe slowly."),
            rhythmText("Levántate y toma un poco de agua.", "Stand up and have some water."),
            rhythmText("Estira las manos, el cuello y la espalda.", "Stretch your hands, neck and back.")
        ]
        return ideas[max(0, shown.count - 1) % ideas.count]
    }
    private var over: String {
        if shown.stage == .back { return rhythmText("Ya estás de vuelta", "You’re back") }
        guard called else { return rhythmText("El descanso terminó", "Your break is over") }
        return shown.absence?.reason == .lunch ? rhythmText("El almuerzo terminó", "Lunch is over") : rhythmText("Se cumplió la hora", "Time’s up")
    }
    private var next: String {
        if shown.paused { return waiting }
        let task = model.preferences.taskEnabled ? model.task : ""
        let length = model.preferences.timerConfiguration.focus
        let time = length == 0 ? rhythmText("sin límite de tiempo", "with no time limit") : rhythmText("\(focusTime(length.minutes)) de foco", "\(focusTime(length.minutes)) of focus")
        return task.isEmpty ? rhythmText("Lo siguiente: \(time).", "Up next: \(time).") : rhythmText("«\(task)», \(time).", "“\(task)”, \(time).")
    }

    /// Escape always gives the screen back. Return only starts the session that is waiting.
    private var keys: some View {
        ZStack {
            Button("") { if armed { if model.breath == nil { model.hideRest() } else { model.cancelBreath() } } }.keyboardShortcut(.cancelAction)
            Button("") { if armed && (ready || model.breath != nil) { model.goOn() } }.keyboardShortcut(.defaultAction)
        }.opacity(0).accessibilityHidden(true)
    }
}
