import SwiftUI
import AtempoCore

private let spanishRhythm = Locale.preferredLanguages.first?.hasPrefix("es") == true
func rhythmText(_ spanish: String, _ english: String) -> String { spanishRhythm ? spanish : english }

struct DailyFocusLine: View {
    let value: DailyFocus

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(rhythmText("Concentración de hoy · \(value.minutes) de \(value.reference) min",
                             "Focus today · \(value.minutes) of \(value.reference) min"), systemImage: "sun.horizon")
            if value.reached {
                Text(rhythmText("Ya te has dedicado este tiempo. Puedes descansar cuando quieras.",
                                "You made time for yourself today. Take a break when you’re ready."))
                    .foregroundStyle(AtempoTheme.muted)
            }
        }.font(.callout).accessibilityElement(children: .combine)
    }
}

private enum SetupStep: Int, CaseIterable {
    case welcome, pace, session, day, privacy, review
    var title: String {
        switch self {
        case .welcome: return rhythmText("Este tiempo es tuyo.", "This time is yours.")
        case .pace: return rhythmText("¿Qué quieres cuidar?", "What needs your attention?")
        case .session: return rhythmText("Encuentra tu ritmo.", "Find your rhythm.")
        case .day: return rhythmText("¿Cuándo es suficiente?", "How much feels right?")
        case .privacy: return rhythmText("Tú eliges.", "It’s your choice.")
        case .review: return rhythmText("A tu ritmo.", "At your own pace.")
        }
    }
}

/// Interpolate along the trail rather than across the sky between steps.
private struct SetupWalker: View, Animatable {
    var progress: Double
    let size: CGSize
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        let x = AscentTrail.start + progress * (AscentTrail.summit - AscentTrail.start)
        let height = min(size.height * 0.225, 42)
        let stage = progress * Double(SetupStep.allCases.count - 1)
        let walking = abs(stage - stage.rounded()) > 0.01
        Hiker(elapsed: progress * 12.5, walking: walking, x: x, terrainSize: size)
            .frame(width: height, height: height * 1.2)
            .position(x: size.width * x, y: size.height * AscentTrail.altitudeY(x) - height * 0.5)
    }
}

/// The same mountain as the timer. The hiker moves with the setup steps, independently of session history.
private struct SetupMountain: View {
    let step: SetupStep
    let breath: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let progress = Double(step.rawValue) / Double(SetupStep.allCases.count - 1)
            ZStack {
                MountainBackdrop()
                TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion || breath == nil)) { time in
                    let elapsed = min(8, max(0, time.date.timeIntervalSince(breath ?? time.date)))
                    let pulse = reduceMotion ? 0 : pow(sin(elapsed * .pi / 8), 2)
                    Canvas { context, bounds in
                        let radius = bounds.width / 2
                        var dust = Path()
                        var seed: UInt64 = 715
                        func random() -> Double {
                            seed = seed &* 6364136223846793005 &+ 1
                            return Double(seed >> 40) / 16777216
                        }
                        for index in 1...1250 {
                            let a = random() * 2 * .pi
                            let r = radius * (index < 1030 ? sqrt(random()) : 1 - 0.05 * random())
                            let dot = 0.34 + 0.6 * random()
                            dust.addEllipse(in: CGRect(x: radius + r * cos(a), y: radius + r * sin(a), width: dot, height: dot))
                        }
                        context.fill(dust, with: .color(AtempoTheme.accent.opacity(0.85)))
                    }
                    .frame(width: size.height * 0.18, height: size.height * 0.18)
                    .scaleEffect(1 + pulse * 0.96)
                    .position(x: size.width * 0.37, y: size.height * 0.21)
                }
                SetupWalker(progress: progress, size: size)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct RhythmSetup: View {
    private let initial: FocusRhythm
    private let reviewing: Bool
    private let hasProfile: Bool
    private let websiteDetails: Bool
    private let save: (FocusRhythm?) -> Bool
    @State private var draft: FocusRhythm
    @State private var step: SetupStep = .welcome
    @State private var breath: Date?
    @State private var failed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var headingFocused: Bool

    init(initial: FocusRhythm, reviewing: Bool, hasProfile: Bool = false, websiteDetails: Bool = false,
         save: @escaping (FocusRhythm?) -> Bool) {
        self.initial = initial
        self.reviewing = reviewing
        self.hasProfile = hasProfile
        self.websiteDetails = websiteDetails
        self.save = save
        _draft = State(initialValue: initial)
    }

    private var position: String { "\(step.rawValue + 1) / \(SetupStep.allCases.count)" }
    private var buttonTitle: String {
        if step == .welcome { return rhythmText("Encontrar mi ritmo", "Find my rhythm") }
        if step == .review {
            #if os(iOS)
            if draft.activity { return rhythmText("Guardar y elegir apps", "Save and choose apps") }
            #endif
            return rhythmText("Guardar mi ritmo", "Save my rhythm")
        }
        return rhythmText("Continuar", "Continue")
    }

    var body: some View {
        Group {
            #if os(macOS)
            HStack(spacing: 0) {
                VStack(spacing: 28) {
                    Spacer()
                    brand
                    SetupMountain(step: step, breath: breath).frame(height: 190)
                    progress
                    Spacer()
                }.frame(width: 340).background(AtempoTheme.surface)
                VStack(spacing: 20) {
                    topBar
                    ScrollView { content.padding(.vertical, 4) }.scrollBounceBehavior(.basedOnSize).id(step)
                    footer
                }.padding(30)
            }.frame(width: 754, height: 510)
            #else
            VStack(spacing: 8) {
                topBar.padding(.horizontal, 23)
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 18) {
                            brand.id("top")
                            SetupMountain(step: step, breath: breath)
                                .frame(height: step == .welcome ? 202 : 136)
                            content.padding(.horizontal, 25)
                        }.padding(.vertical, 10)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: step) { reader.scrollTo("top", anchor: .top) }
                }
                progress
                footer.padding(.horizontal, 24).padding(.bottom, 12)
            }
            #endif
        }
        .foregroundStyle(AtempoTheme.ink).background(AtempoTheme.paper.ignoresSafeArea())
        .tint(AtempoTheme.accent)
        .interactiveDismissDisabled(!reviewing)
        .task(id: breath) {
            guard let breath else { return }
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            if self.breath == breath { self.breath = nil }
        }
    }

    private var brand: some View {
        HStack(spacing: 8) {
            Canvas { context, size in
                var rays = Path()
                for ray in 0...22 {
                    let a = Double(ray) * .pi / 22
                    for r in [5.0, 17.0] {
                        let p = CGPoint(x: size.width / 2 + cos(a) * r, y: size.height - 1 - sin(a) * r)
                        if r == 5 { rays.move(to: p) } else { rays.addLine(to: p) }
                    }
                }
                context.stroke(rays, with: .color(AtempoTheme.accent), lineWidth: 0.9)
            }.frame(width: 36, height: 19).accessibilityHidden(true)
            Text("Atempo").font(.system(.title, design: .serif))
        }
    }
    private var progress: some View {
        HStack(spacing: 7) {
            ForEach(SetupStep.allCases, id: \.self) { item in
                Capsule().fill(item.rawValue <= step.rawValue ? AtempoTheme.accent : AtempoTheme.line)
                    .frame(width: item == step ? 21 : 5, height: 5)
            }
        }.accessibilityHidden(true)
    }
    private var topBar: some View {
        HStack {
            Button { move(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 36, height: 44, alignment: .leading)
            }.accessibilityLabel(rhythmText("Atrás", "Back")).opacity(step == .welcome ? 0 : 1).disabled(step == .welcome)
            #if ATEMPO_DEV
            Menu {
                Button(rhythmText("Volver al inicio", "Restart guide")) {
                    draft = initial
                    move(-step.rawValue)
                }
                Divider()
                ForEach(SetupStep.allCases, id: \.self) { page in
                    Button("\(page.rawValue + 1) · \(page.title)") { move(page.rawValue - step.rawValue) }
                }
            } label: {
                Label("Dev · \(position)", systemImage: "chevron.down").monospacedDigit()
            }.fixedSize()
            #else
            Text(position).monospacedDigit().foregroundStyle(AtempoTheme.muted)
            #endif
            Spacer()
            Button(reviewing ? rhythmText("Cancelar", "Cancel") : rhythmText("Más tarde", "Later")) {
                failed = !save(nil)
            }.frame(minHeight: 44)
        }.buttonStyle(.plain)
    }
    private var footer: some View {
        VStack(spacing: 10) {
            if failed {
                Text(rhythmText("No se pudo guardar. Vuelve a intentarlo.", "Couldn’t save your changes. Please try again."))
                    .font(.callout).foregroundStyle(AtempoTheme.amber)
            }
            Button {
                if step == .review { failed = !save(draft) }
                else { move(1) }
            } label: {
                Text(buttonTitle).font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(AtempoTheme.onAccent).background(AtempoTheme.accent, in: Capsule())
                    .contentShape(Capsule())
            }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
        }
    }
    private func move(_ direction: Int) {
        guard let next = SetupStep(rawValue: step.rawValue + direction) else { return }
        breath = nil
        failed = false
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { step = next }
        headingFocused = true
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(step.title).font(.system(.largeTitle, design: .serif)).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
            switch step {
            case .welcome:
                hint(rhythmText("Hay días para avanzar y días para ir despacio. Elige cuánto tiempo dedicar a una cosa y cuándo descansar.",
                                "Some days are for making progress. Others call for a slower pace. Choose how long to focus and when to rest."))
                Button { breath = breath == nil ? Date() : nil } label: {
                    HStack {
                        Image(systemName: "wind")
                        if let breath {
                            TimelineView(.periodic(from: breath, by: 1)) { tick in
                                Text(tick.date.timeIntervalSince(breath) < 4 ? rhythmText("Inhala", "Breathe in") : rhythmText("Exhala", "Breathe out"))
                            }
                        } else { Text(rhythmText("Respirar un momento", "Take a breath")) }
                    }.frame(minHeight: 44).foregroundStyle(AtempoTheme.accent)
                }.buttonStyle(.plain)
                hint(rhythmText("Puedes empezar sin cuenta y cambiar tu plan cuando quieras.", "Start without an account. Change your plan whenever you like."))
            case .pace:
                hint(rhythmText("Elige un punto de partida. Podrás ajustar los minutos después.", "Choose a starting point. You can adjust the minutes next."))
                ForEach(FocusRhythm.Pace.allCases, id: \.self) { pace in
                    choice(paceName(pace), detail: "\(pace.rawValue) min", selected: draft.minutes == pace.rawValue) {
                        draft.choose(pace)
                    }
                }
            case .session:
                durationControls
            case .day:
                hint(rhythmText("¿Cuánto tiempo te gustaría reservar al día para concentrarte? Al llegar, verás una invitación a descansar. El reloj seguirá su curso.",
                                "How much time would you like to set aside for focus each day? At that point you’ll see a gentle invitation to rest. The timer keeps running."))
                Text(rhythmText("Minutos al día", "Daily minutes")).font(.headline)
                Picker(rhythmText("Minutos al día", "Daily minutes"), selection: $draft.daily) {
                    ForEach(FocusRhythm.dailyChoices, id: \.self) { value in
                        Text(value == 0 ? rhythmText("Libre", "Off") : String(value)).tag(value)
                    }
                }.labelsHidden().pickerStyle(.segmented)
                hint(rhythmText("Solo cuenta el tiempo del temporizador en este dispositivo. Cada día empieza de nuevo.",
                                "Only focus timer time on this device counts. Every day starts fresh."))
            case .privacy:
                privacy
            case .review:
                review
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.body).lineSpacing(2).foregroundStyle(AtempoTheme.muted).fixedSize(horizontal: false, vertical: true)
    }

    private func paceName(_ pace: FocusRhythm.Pace) -> String {
        switch pace {
        case .gentle: return rhythmText("Empezar sin prisa", "Start gently")
        case .balanced: return rhythmText("Hacer una cosa a la vez", "Do one thing at a time")
        case .deep: return rhythmText("Profundizar en una idea", "Stay with one idea")
        }
    }
    private func choice(_ title: String, detail: String = "", selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(AtempoTheme.accent)
                Text(title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !detail.isEmpty { Text(detail).foregroundStyle(AtempoTheme.muted).fixedSize() }
            }.frame(minHeight: 44).contentShape(Rectangle())
                .overlay(alignment: .bottom) { Rectangle().fill(AtempoTheme.line).frame(height: 0.5) }
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
    @ViewBuilder private var durationControls: some View {
        hint(rhythmText("Deja espacio para levantarte, mirar lejos o tomar agua.", "Leave room to stretch, look outside or get a glass of water."))
        minutePicker(rhythmText("Concentración", "Focus"), value: $draft.minutes, options: FocusRhythm.sessions)
        #if os(macOS)
        minutePicker(rhythmText("Pausa corta", "Short break"), value: $draft.rest, options: [5, 10, 15])
        if hasProfile && changesTimer {
            hint(rhythmText("Se usará el temporizador personalizado. Tu perfil se conserva.", "This switches to Custom. Your saved profile stays intact."))
        }
        #else
        Toggle(rhythmText("Respirar 8 segundos antes de empezar", "Breathe for 8 seconds before starting"), isOn: $draft.guided)
        #endif
    }
    private var changesTimer: Bool { initial.minutes != draft.minutes || initial.rest != draft.rest }

    private func minutePicker(_ title: String, value: Binding<Int>, options: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.headline)
            Picker(title, selection: value) {
                ForEach(Set(options + [value.wrappedValue]).sorted(), id: \.self) { minutes in
                    Text("\(minutes) min").tag(minutes)
                }
            }.labelsHidden().pickerStyle(.segmented)
        }
    }
    @ViewBuilder private var privacy: some View {
        #if os(macOS)
        hint(rhythmText("Puedes registrar qué app está en primer plano y cuánto tiempo la usas. Se excluye la inactividad.",
                        "You can track the app in front and how long you use it. Idle time is excluded."))
        choice(rhythmText("Solo temporizador", "Timer only"), selected: !draft.activity) { draft.activity = false }
        choice(rhythmText("Registrar uso de apps en este Mac", "Track apps on this Mac"), selected: draft.activity) { draft.activity = true }
        hint(websiteDetails
             ? rhythmText("El registro es local e incluye los dominios de los navegadores que ya autorizaste.", "Tracking stays local and includes domains from browsers you already enabled.")
             : rhythmText("El registro es local. Los sitios web se activan aparte en Ajustes.", "Tracking is local. Website details are a separate choice in Settings."))
        #else
        hint(rhythmText("Puedes pausar distracciones durante cada sesión. Al guardar, iOS te pedirá acceso a Tiempo en pantalla si hace falta.",
                        "You can pause distractions during focus. After you save, iOS will ask for Screen Time access if needed."))
        choice(rhythmText("Solo temporizador", "Timer only"), selected: !draft.activity) { draft.activity = false }
        choice(rhythmText("Elegir apps para pausar", "Choose apps to pause"), selected: draft.activity) { draft.activity = true }
        hint(rhythmText("Las apps solo se bloquean al iniciar una sesión. Puedes terminar antes.", "Apps are shielded only when you start a session. You can end it early."))
        #endif
    }
    @ViewBuilder private var review: some View {
        let off = rhythmText("Sin meta", "Off")
        LabeledContent(rhythmText("Concentración", "Focus"), value: "\(draft.minutes) min")
        #if os(macOS)
        LabeledContent(rhythmText("Pausa corta", "Short break"), value: "\(draft.rest) min")
        LabeledContent(rhythmText("Uso de apps", "App tracking"), value: draft.activity ? rhythmText("En este Mac", "On this Mac") : rhythmText("No", "Off"))
        #else
        LabeledContent(rhythmText("Respiración", "Breathing"), value: draft.guided ? "8 s" : rhythmText("No", "Off"))
        LabeledContent(rhythmText("Pausar apps", "Pause apps"), value: draft.activity ? rhythmText("Elegir al guardar", "Choose after saving") : rhythmText("No", "Off"))
        #endif
        LabeledContent(rhythmText("Referencia diaria", "Daily focus"), value: draft.daily == 0 ? off : "\(draft.daily) min")
        Divider()
        hint(rhythmText("Tú decides cuándo empezar. Si hoy necesitas menos tiempo, también está bien.",
                        "You decide when to start. It’s okay if you need less time today."))
    }
}
