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

enum SetupStep: Int, CaseIterable {
    case welcome, aids, apps, session, day, privacy, review

    /// Only ask about what the person picked. Without a choice, the timer is the starting point.
    static func route(for aids: Set<FocusAid>) -> [SetupStep] {
        allCases.filter { step in
            switch step {
            case .session: return aids.isEmpty || aids.contains(.timer)
            #if os(macOS)
            case .apps: return aids.contains(.apps)
            case .privacy: return aids.contains(.usage)
            #else
            // iPhone opens the system picker after saving.
            case .apps: return false
            case .privacy: return aids.contains(.apps)
            #endif
            default: return true
            }
        }
    }
    static let offered = route(for: Set(FocusAid.allCases))

    var title: String {
        switch self {
        case .welcome: return rhythmText("Este tiempo es tuyo.", "This time is yours.")
        case .aids: return rhythmText("¿Cómo quieres mejorar tu foco?", "What would help you focus?")
        case .apps: return rhythmText("¿Qué te distrae?", "What pulls you away?")
        case .session: return rhythmText("Encuentra tu ritmo.", "Find your rhythm.")
        case .day: return rhythmText("¿Cuándo es suficiente?", "How much feels right?")
        case .privacy: return rhythmText("Tú eliges.", "It’s your choice.")
        case .review: return rhythmText("A tu ritmo.", "At your own pace.")
        }
    }
}

extension FocusAid {
    #if os(macOS)
    static let offered = allCases
    #else
    static let offered = allCases.filter { $0 != .usage }
    #endif
    var title: String {
        switch self {
        case .task: return rhythmText("Una tarea a la vez", "One task at a time")
        case .apps: return rhythmText("Bloquear apps", "Block apps")
        case .usage: return rhythmText("Ver en qué se va mi tiempo", "See where my time goes")
        case .calm: return rhythmText("Sesiones de calma", "Calm sessions")
        case .timer: return rhythmText("Temporizadores", "Timers")
        }
    }
    var detail: String {
        switch self {
        case .task: return rhythmText("Escribe qué vas a hacer.", "Write down what you’ll do.")
        case .apps: return rhythmText("Pausa lo que te distrae.", "Pause what distracts you.")
        case .usage: return rhythmText("Registra tus apps, solo en este Mac.", "Tracks your apps, only on this Mac.")
        case .calm: return rhythmText("Respira antes de cada sesión.", "Breathe before each session.")
        case .timer: return rhythmText("Decide cuánto dura cada sesión.", "Set how long each session lasts.")
        }
    }
    var symbol: String {
        switch self {
        case .task: return "pencil.line"
        case .apps: return "hand.raised"
        case .usage: return "shoeprints.fill"
        case .calm: return "wind"
        case .timer: return "timer"
        }
    }
}

/// Interpolate along the trail rather than across the sky between steps.
private struct SetupWalker: View, Animatable {
    var progress: Double
    let destination: Double
    let size: CGSize
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        let x = AscentTrail.start + progress * (AscentTrail.summit - AscentTrail.start)
        let height = min(size.height * 0.225, 42)
        Hiker(elapsed: progress * 12.5, walking: abs(progress - destination) > 0.002, x: x, terrainSize: size)
            .frame(width: height, height: height * 1.2)
            .position(x: size.width * x, y: size.height * AscentTrail.altitudeY(x) - height * 0.5)
    }
}

/// What the person packs for the climb: a flag for the task at the summit, cairns that pace the trail
/// and the footprints left behind when time is recorded.
private struct TrailMarks: View, Animatable {
    var flag: Double
    var cairns: Double
    var prints: Double
    var progress: Double
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(flag, cairns), AnimatablePair(prints, progress)) }
        set { flag = newValue.first.first; cairns = newValue.first.second; prints = newValue.second.first; progress = newValue.second.second }
    }

    var body: some View {
        Canvas { context, size in
            let unit = min(size.height / 136, 1.5)
            func ground(_ x: Double) -> CGPoint { CGPoint(x: size.width * x, y: size.height * AscentTrail.altitudeY(x)) }
            if flag > 0.01 {
                let foot = ground(AscentTrail.summit + 0.022)
                let top = CGPoint(x: foot.x, y: foot.y - 25 * unit * flag)
                var pole = Path()
                pole.move(to: foot)
                pole.addLine(to: top)
                context.stroke(pole, with: .color(AtempoTheme.ink), style: StrokeStyle(lineWidth: 1.4 * unit, lineCap: .round))
                var cloth = Path()
                cloth.move(to: top)
                cloth.addQuadCurve(to: CGPoint(x: top.x + 15 * unit * flag, y: top.y + 5 * unit),
                                   control: CGPoint(x: top.x + 8 * unit * flag, y: top.y - 1 * unit))
                cloth.addLine(to: CGPoint(x: top.x, y: top.y + 10 * unit * flag))
                cloth.closeSubpath()
                context.fill(cloth, with: .color(AtempoTheme.accent.opacity(flag)))
            }
            if prints > 0.01 {
                let hiker = AscentTrail.start + progress * (AscentTrail.summit - AscentTrail.start)
                for (index, x) in stride(from: 0.055, to: hiker - 0.02, by: 0.021).enumerated() {
                    let shown = min(1, max(0, prints * 2 - x))
                    let slope = (ground(x + 0.01).y - ground(x - 0.01).y) / (size.width * 0.02)
                    var step = context
                    step.translateBy(x: ground(x).x, y: ground(x).y + (index.isMultiple(of: 2) ? 3.2 : 6.4) * unit)
                    step.rotate(by: .radians(atan(slope)))
                    step.fill(Path(ellipseIn: CGRect(x: -2.5 * unit, y: -1.1 * unit, width: 5 * unit, height: 2.2 * unit)),
                              with: .color(AtempoTheme.accent.opacity(shown)))
                }
            }
            for index in 0..<4 {
                // Each cairn settles a moment after the one below it on the trail.
                let grown = min(1, max(0, cairns * 1.9 - Double(index) * 0.3))
                guard grown > 0.01 else { continue }
                var y = ground(0.40 + 0.105 * Double(index)).y
                let x = ground(0.40 + 0.105 * Double(index)).x
                for (width, height) in [(9.0, 4.6), (6.6, 3.8), (4.2, 3.0)] {
                    let w = width * unit * grown, h = height * unit * grown
                    context.fill(Path(ellipseIn: CGRect(x: x - w / 2, y: y - h, width: w, height: h)),
                                 with: .color(AtempoTheme.ink.opacity(0.92 * grown)))
                    y -= h * 0.94
                }
            }
        }
    }
}

/// Distractions lie over the trail as dotted mist. Dealing with them opens the way.
private struct TrailMist: View {
    let present: Bool
    private static let grains: [(x: Double, y: Double, size: Double)] = {
        var seed: UInt64 = 4021
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1
            return Double(seed >> 40) / 16777216
        }
        return (0..<1500).map { _ in
            let x = 0.36 + 0.5 * random()
            let spread = (random() + random() + random() - 1.5) * 0.2
            let wave = 0.035 * sin(x * 31) + 0.02 * sin(x * 57)
            return (x, AscentTrail.altitudeY(x) - 0.045 + wave + spread, 0.6 + 1.0 * random())
        }
    }()

    var body: some View {
        GeometryReader { proxy in
            ForEach([false, true], id: \.self) { right in
                Canvas { context, size in
                    var path = Path()
                    for (index, grain) in Self.grains.enumerated() where (index % 2 == 0) == right {
                        path.addEllipse(in: CGRect(x: size.width * grain.x, y: size.height * grain.y,
                                                   width: grain.size, height: grain.size))
                    }
                    context.fill(path, with: .color(AtempoTheme.ink.opacity(0.62)))
                }
                .offset(x: present ? 0 : proxy.size.width * (right ? 0.16 : -0.16), y: present ? 0 : -proxy.size.height * 0.05)
                .opacity(present ? 1 : 0)
            }
        }
    }
}

/// The same mountain as the timer. The hiker moves with the setup steps, independently of session history.
private struct SetupLandscape: View {
    let progress: Double
    let aids: Set<FocusAid>
    let misty: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                MountainBackdrop()
                TrailMarks(flag: aids.contains(.task) ? 1 : 0, cairns: aids.contains(.timer) ? 1 : 0,
                           prints: aids.contains(.usage) ? 1 : 0, progress: progress)
                SetupWalker(progress: progress, destination: progress, size: proxy.size)
                TrailMist(present: misty)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

private struct LandscapeBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

struct RhythmBrand: View {
    var font: Font.TextStyle = .title

    var body: some View {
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
            Text("Sielio Focus").font(.system(font, design: .serif))
        }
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
    @State private var route: [SetupStep]
    @State private var breath: Date?
    /// The breathing scene has taken over the guide.
    @State private var open = false
    /// The breath is over and the hiker is on the way to the next step.
    @State private var arrived = false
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
        // Reviewing always offers the session length, since that is the usual reason to come back.
        // A first visit starts blank, apart from tracking or blocking someone had already turned on.
        let draft = FocusRhythm(minutes: initial.minutes, rest: initial.rest, daily: initial.daily,
                                aids: reviewing ? initial.aids.union([.timer]) : initial.aids.intersection([.apps, .usage]),
                                blocked: initial.blocked)
        _draft = State(initialValue: draft)
        _route = State(initialValue: SetupStep.route(for: draft.aids))
    }

    private var index: Int { route.firstIndex(of: step) ?? 0 }
    private var position: String { "\(index + 1) / \(route.count)" }
    /// Fixed per step, so adding or removing steps never sends the hiker back down.
    private func progress(to step: SetupStep) -> Double { Double(step.rawValue) / Double(SetupStep.allCases.count - 1) }
    private var buttonTitle: String {
        if step == .welcome { return rhythmText("Respirar un momento", "Take a breath") }
        if step == .review {
            #if os(iOS)
            if draft.aids.contains(.apps) { return rhythmText("Guardar y elegir apps", "Save and choose apps") }
            #endif
            return rhythmText("Guardar mi ritmo", "Save my rhythm")
        }
        return rhythmText("Continuar", "Continue")
    }

    var body: some View {
        guide
            .allowsHitTesting(breath == nil).accessibilityHidden(breath != nil)
            .animation(open ? .easeOut(duration: 0.7) : .easeInOut(duration: 0.8).delay(reduceMotion ? 0 : 1.4)) {
                $0.opacity(open ? 0 : 1)
            }
            .overlayPreferenceValue(LandscapeBounds.self) { anchor in
                if let breath, let anchor {
                    GeometryReader { proxy in
                        BreathScene(start: breath, origin: proxy[anchor], open: open, onOpen: {
                            withAnimation(.easeInOut(duration: reduceMotion ? 0.6 : 2.2)) { open = true }
                        }, onFinish: finishBreath) {
                            SetupLandscape(progress: arrived ? progress(to: .aids) : 0, aids: draft.aids,
                                           misty: arrived && !draft.aids.contains(.apps))
                        }
                    }
                }
            }
            .foregroundStyle(AtempoTheme.ink).background(AtempoTheme.paper.ignoresSafeArea())
            .tint(AtempoTheme.accent)
            .interactiveDismissDisabled(!reviewing)
            .onChange(of: draft.aids) {
                // Declining later in the guide keeps the remaining steps in place.
                if step == .aids { route = SetupStep.route(for: draft.aids) }
            }
    }

    private var guide: some View {
        Group {
            #if os(macOS)
            HStack(spacing: 0) {
                VStack(spacing: 28) {
                    Spacer()
                    RhythmBrand()
                    landscape.frame(height: 190)
                    progress
                    Spacer()
                }.frame(width: 340).background(AtempoTheme.surface)
                VStack(spacing: 20) {
                    topBar
                    ScrollView { content.padding(.vertical, 4) }.scrollBounceBehavior(.basedOnSize).id(step)
                    footer
                }.padding(30)
            }.frame(width: 754, height: 560)
            #else
            VStack(spacing: 8) {
                topBar.padding(.horizontal, 23)
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 18) {
                            RhythmBrand()
                            landscape.frame(height: step == .welcome ? 202 : 136)
                            content.padding(.horizontal, 25)
                        }.padding(.vertical, 10).id("top")
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: step) { reader.scrollTo("top", anchor: .top) }
                }
                progress
                footer.padding(.horizontal, 24).padding(.bottom, 12)
            }
            #endif
        }
    }

    private var landscape: some View {
        let calm = breath == nil && step != .welcome && draft.aids.contains(.calm)
        return GeometryReader { proxy in
            let moon = SetupMoon.frame(in: CGRect(origin: .zero, size: proxy.size))
            SetupLandscape(progress: progress(to: step), aids: draft.aids,
                           misty: step == .aids && !draft.aids.contains(.apps))
            MoonDust(fullness: calm ? 1 : 0, loose: calm ? 1 : 0)
                .frame(width: moon.width * MoonDust.reach, height: moon.height * MoonDust.reach)
                .position(x: moon.midX, y: moon.midY)
                .animation(reduceMotion ? nil : .easeInOut(duration: 1.1), value: calm)
        }
        // The breathing scene draws this same landscape while it is open.
        .opacity(breath == nil || reduceMotion ? 1 : 0)
        .anchorPreference(key: LandscapeBounds.self, value: .bounds) { $0 }
    }

    private var progress: some View {
        HStack(spacing: 7) {
            ForEach(route, id: \.self) { item in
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
                    draft = FocusRhythm()
                    jump(to: .welcome)
                }
                Divider()
                ForEach(Array(SetupStep.offered.enumerated()), id: \.element) { number, page in
                    Button("\(number + 1) · \(page.title)") { jump(to: page) }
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
                else if step == .welcome { breathe() }
                else { move(1) }
            } label: {
                HStack(spacing: 9) {
                    if step == .welcome { Image(systemName: "wind").accessibilityHidden(true) }
                    Text(buttonTitle)
                }.font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(AtempoTheme.onAccent).background(AtempoTheme.accent, in: Capsule())
                    .contentShape(Capsule())
            }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
            if step == .welcome {
                Button { move(1) } label: {
                    Text(rhythmText("Seguir sin respirar", "Continue without it")).foregroundStyle(AtempoTheme.muted)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
    private func move(_ direction: Int) {
        guard breath == nil, route.indices.contains(index + direction) else { return }
        go(to: route[index + direction])
    }
    private func go(to next: SetupStep) {
        failed = false
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { step = next }
        headingFocused = true
    }
    #if ATEMPO_DEV
    private func jump(to page: SetupStep) {
        route = SetupStep.route(for: draft.aids)
        if !route.contains(page) { route = SetupStep.offered }
        go(to: page)
    }
    #endif

    private func breathe() {
        guard breath == nil else { return }
        failed = false
        arrived = false
        breath = Date()
    }
    /// Swap the step behind the open scene, then let the landscape carry the person to it.
    private func finishBreath() {
        guard breath != nil, !arrived else { return }
        step = .aids
        withAnimation(.easeInOut(duration: reduceMotion ? 0.6 : 2), completionCriteria: .logicallyComplete) {
            arrived = true
            open = false
        } completion: {
            breath = nil
            headingFocused = true
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(step.title).font(.system(.largeTitle, design: .serif)).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
            switch step {
            case .welcome:
                hint(rhythmText("Hay días para avanzar y días para ir despacio. Elige cuánto tiempo dedicar a una cosa y cuándo descansar.",
                                "Some days are for making progress. Others call for a slower pace. Choose how long to focus and when to rest."))
                hint(rhythmText("Empieza con dos respiraciones lentas. Es menos de medio minuto.",
                                "Begin with two slow breaths. It takes less than half a minute."))
                hint(rhythmText("Puedes empezar sin cuenta y cambiar tu plan cuando quieras.", "Start without an account. Change your plan whenever you like."))
            case .aids:
                hint(rhythmText("Elige una o varias.", "Pick one or more."))
                VStack(spacing: 0) { ForEach(FocusAid.offered, id: \.self, content: aidRow) }
                    #if os(iOS)
                    .sensoryFeedback(.selection, trigger: draft.aids)
                    #endif
            case .apps:
                #if os(macOS)
                hint(rhythmText("Quedan en pausa durante tus sesiones. Si necesitas una, puedes pausar la sesión y abrirla.",
                                "They pause during your sessions. If you need one, you can pause the session and open it."))
                BlockedAppPicker(selection: $draft.blocked)
                #else
                EmptyView()
                #endif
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

    private func aidRow(_ aid: FocusAid) -> some View {
        let selected = draft.aids.contains(aid)
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.8)) { draft.aids.formSymmetricDifference([aid]) }
        } label: {
            HStack(spacing: 13) {
                Image(systemName: aid.symbol).font(.title3).foregroundStyle(AtempoTheme.accent).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(aid.title).font(.body.weight(.medium))
                    Text(aid.detail).font(.callout).foregroundStyle(AtempoTheme.muted)
                }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(selected ? AtempoTheme.accent : AtempoTheme.muted)
                    .contentTransition(.symbolEffect(.replace))
            }.padding(.vertical, 9).frame(minHeight: 48).contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if aid != FocusAid.offered.last { Rectangle().fill(AtempoTheme.line).frame(height: 0.5) }
                }
        }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(selected ? .isSelected : [])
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
        choice(rhythmText("No registrar", "Don’t track"), selected: !draft.aids.contains(.usage)) { draft.aids.remove(.usage) }
        choice(rhythmText("Registrar uso de apps en este Mac", "Track apps on this Mac"), selected: draft.aids.contains(.usage)) { draft.aids.insert(.usage) }
        hint(websiteDetails
             ? rhythmText("El registro es local e incluye los dominios de los navegadores que ya autorizaste.", "Tracking stays local and includes domains from browsers you already enabled.")
             : rhythmText("El registro es local. Los sitios web se activan aparte en Ajustes.", "Tracking is local. Website details are a separate choice in Settings."))
        #else
        hint(rhythmText("Puedes pausar distracciones durante cada sesión. Al guardar, iOS te pedirá acceso a Tiempo en pantalla si hace falta.",
                        "You can pause distractions during focus. After you save, iOS will ask for Screen Time access if needed."))
        choice(rhythmText("Solo temporizador", "Timer only"), selected: !draft.aids.contains(.apps)) { draft.aids.remove(.apps) }
        choice(rhythmText("Elegir apps para pausar", "Choose apps to pause"), selected: draft.aids.contains(.apps)) { draft.aids.insert(.apps) }
        hint(rhythmText("Las apps solo se bloquean al iniciar una sesión. Puedes terminar antes.", "Apps are shielded only when you start a session. You can end it early."))
        #endif
    }
    @ViewBuilder private var review: some View {
        let off = rhythmText("No", "Off")
        LabeledContent(rhythmText("Concentración", "Focus"), value: "\(draft.minutes) min")
        #if os(macOS)
        LabeledContent(rhythmText("Pausa corta", "Short break"), value: "\(draft.rest) min")
        #endif
        LabeledContent(rhythmText("Escribir la tarea", "Write down the task"),
                       value: draft.aids.contains(.task) ? rhythmText("Antes de empezar", "Before starting") : off)
        LabeledContent(rhythmText("Respiración", "Breathing"),
                       value: draft.aids.contains(.calm) ? "\(Int(BreathGuide.session.duration)) s" : off)
        #if os(macOS)
        LabeledContent(rhythmText("Bloquear apps", "Block apps"), value: !draft.aids.contains(.apps) ? off
                       : draft.blocked.isEmpty ? rhythmText("Sin elegir", "None chosen") : draft.blocked.count == 1 ? "1 app" : "\(draft.blocked.count) apps")
        LabeledContent(rhythmText("Uso de apps", "App tracking"),
                       value: draft.aids.contains(.usage) ? rhythmText("En este Mac", "On this Mac") : off)
        #else
        LabeledContent(rhythmText("Bloquear apps", "Block apps"),
                       value: draft.aids.contains(.apps) ? rhythmText("Elegir al guardar", "Choose after saving") : off)
        #endif
        LabeledContent(rhythmText("Referencia diaria", "Daily focus"), value: draft.daily == 0 ? rhythmText("Sin meta", "Off") : "\(draft.daily) min")
        Divider()
        hint(rhythmText("Tú decides cuándo empezar. Si hoy necesitas menos tiempo, también está bien.",
                        "You decide when to start. It’s okay if you need less time today."))
    }
}
