import SwiftUI
import AtempoCore

/// The moon and the loose grains around it. A fixed seed keeps every drawing identical.
private enum MoonGrains {
    struct Grain {
        let angle, radius, size, phase: Double
    }

    private static func make(_ count: Int, seed start: UInt64, radius: (Double) -> Double, keep: (CGPoint) -> Double) -> [Grain] {
        var seed = start
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1
            return Double(seed >> 40) / 16777216
        }
        var grains: [Grain] = []
        while grains.count < count {
            let angle = random() * 2 * .pi, r = radius(random())
            let chance = random(), size = random(), phase = random() * 2 * .pi
            guard chance < keep(CGPoint(x: r * cos(angle), y: r * sin(angle))) else { continue }
            grains.append(Grain(angle: angle, radius: r, size: size, phase: phase))
        }
        return grains
    }

    /// Light falls from the upper left, with two quiet seas and a clear rim.
    static let body = make(6000, seed: 715, radius: { sqrt($0) }) { point in
        let r = hypot(point.x, point.y)
        let light = max(0, -0.55 * point.x - 0.45 * point.y + 0.7 * sqrt(max(0, 1 - r * r)))
        let seas = 0.5 * exp(-pow(hypot(point.x - 0.12, point.y + 0.26) * 3.4, 2))
            + 0.4 * exp(-pow(hypot(point.x + 0.32, point.y - 0.24) * 4.2, 2))
        return min(1, 0.1 + 0.8 * light * light + (r > 0.965 ? 0.45 : 0)) * (1 - seas)
    }
    static let loose = make(900, seed: 2203, radius: { 0.12 + 1.05 * $0 }) { _ in 1 }
}

/// Breathing in gathers the grains and fills the moon. Breathing out lets them drift away.
struct MoonDust: View, Animatable {
    var fullness: Double
    /// How visible the loose grains are. The moon in the guide keeps them hidden.
    var loose = 1.0
    var time: TimeInterval = 0
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(fullness, loose) }
        set { fullness = newValue.first; loose = newValue.second }
    }

    var body: some View {
        Canvas { context, size in
            // Leave room inside the canvas for the grains that drift out.
            let radius = min(size.width, size.height) / 2 / Self.reach * (0.74 + 0.26 * fullness)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let scale = max(0.55, sqrt(radius / 34))
            func dot(_ grain: MoonGrains.Grain, _ distance: Double, _ angle: Double, in path: inout Path) {
                let side = (0.34 + 0.62 * grain.size) * scale
                path.addEllipse(in: CGRect(x: center.x + distance * cos(angle) - side / 2,
                                           y: center.y + distance * sin(angle) - side / 2, width: side, height: side))
            }
            var dust = Path()
            // A small moon needs fewer grains to keep its texture.
            for grain in MoonGrains.body.prefix(Int(900 + radius * 52)) {
                let drift = time == 0 ? 0 : 0.012 * sin(time * 0.6 + grain.phase)
                dot(grain, radius * (grain.radius + drift), grain.angle + time * 0.008, in: &dust)
            }
            context.fill(dust, with: .color(AtempoTheme.accent.opacity(0.78 + 0.16 * fullness)))
            guard loose > 0.01 else { return }
            let away = 1 - fullness
            let bands = 5
            for band in 0..<bands {
                var path = Path()
                for index in stride(from: band, to: MoonGrains.loose.count, by: bands) {
                    let grain = MoonGrains.loose[index]
                    let distance = radius * (1.02 + 0.1 * grain.radius + away * grain.radius * 0.98)
                    dot(grain, distance, grain.angle + away * 0.5 + time * 0.02, in: &path)
                }
                let twinkle = time == 0 ? 1 : 0.82 + 0.18 * sin(time * 0.9 + Double(band) * 1.3)
                context.fill(path, with: .color(AtempoTheme.accent.opacity(loose * twinkle * (0.42 + 0.38 * fullness))))
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
    /// Canvas radius over moon radius.
    static let reach = 1.7
}

extension BreathGuide.Phase {
    var words: String {
        switch self {
        case .settle: return rhythmText("Ponte a gusto", "Get comfortable")
        case .inhale: return rhythmText("Inhala", "Breathe in")
        case .exhale, .done: return rhythmText("Exhala", "Breathe out")
        }
    }
}

/// Words that follow the breath, announced to VoiceOver and felt on iPhone.
private struct BreathWords: View {
    let phase: BreathGuide.Phase
    let font: Font
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Text(phase.words).font(font).id(phase.words)
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
        }
        .animation(.easeInOut(duration: 0.9), value: phase.words)
        #if os(iOS)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.55), trigger: phase)
        #endif
        .onChange(of: phase, initial: true) { AccessibilityNotification.Announcement(phase.words).post() }
    }
}

/// The breath that opens a calm session, sized to sit where the timer does.
struct BreathCue: View {
    let start: Date
    var guide = BreathGuide.session
    var height: CGFloat = 150
    var font = Font.title2
    var alignment = HorizontalAlignment.center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tick in
            let elapsed = max(0, tick.date.timeIntervalSince(start))
            VStack(alignment: alignment, spacing: 6) {
                MoonDust(fullness: reduceMotion ? 0.5 : guide.fullness(at: elapsed), time: reduceMotion ? 0 : elapsed)
                    .frame(width: height, height: height)
                TimelineView(.periodic(from: start, by: 0.25)) { beat in
                    BreathWords(phase: guide.phase(at: max(0, beat.date.timeIntervalSince(start))), font: font)
                }
            }
        }
    }
}

/// A full-screen breath. The landscape and its moon leave their place, and return to it at the end.
struct BreathScene<Landscape: View>: View {
    let start: Date
    let origin: CGRect
    let open: Bool
    var guide = BreathGuide.welcome
    let onOpen: () -> Void
    let onFinish: () -> Void
    @ViewBuilder let landscape: () -> Landscape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tick in
                let elapsed = max(0, tick.date.timeIntervalSince(start))
                BreathStage(open: reduceMotion || open ? 1 : 0, origin: origin,
                            fullness: reduceMotion ? 0.5 : guide.fullness(at: elapsed),
                            time: reduceMotion ? 0 : elapsed, landscape: landscape())
            }
            GeometryReader { proxy in
                TimelineView(.periodic(from: start, by: 0.25)) { tick in
                    BreathWords(phase: guide.phase(at: tick.date.timeIntervalSince(start)),
                                font: proxy.size.width > 1000 ? .system(size: 44, design: .serif) : .system(.largeTitle, design: .serif))
                }
                .position(x: proxy.size.width / 2, y: proxy.size.height * BreathStage<Landscape>.wordsY)
                Button(rhythmText("Continuar", "Continue"), action: onFinish)
                    .buttonStyle(.plain).foregroundStyle(AtempoTheme.muted)
                    .frame(minWidth: 120, minHeight: 44).contentShape(Rectangle())
                    .keyboardShortcut(.cancelAction)
                    .position(x: proxy.size.width / 2, y: proxy.size.height - 34)
            }
            .animation(open ? .easeInOut(duration: 0.9).delay(reduceMotion ? 0 : 1.5) : .easeOut(duration: 0.5)) { $0.opacity(open ? 1 : 0) }
        }
        .opacity(reduceMotion && !open ? 0 : 1)
        .accessibilityAddTraits(.isModal)
        .onAppear(perform: onOpen)
        .task(id: start) {
            do { try await Task.sleep(for: .seconds(guide.duration)) } catch { return }
            onFinish()
        }
    }
}

/// Interpolates the landscape and the moon together, so neither appears out of nowhere.
private struct BreathStage<Landscape: View>: View, Animatable {
    var open: Double
    let origin: CGRect
    let fullness: Double
    let time: TimeInterval
    let landscape: Landscape
    var animatableData: Double {
        get { open }
        set { open = newValue }
    }
    static var wordsY: Double { 0.575 }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let height = min(size.width * 0.52, size.height * 0.46)
            // On a whole display the artwork keeps its grain instead of stretching to the edges.
            let width = min(size.width, max(1200, origin.width))
            let ground = lerp(origin, CGRect(x: (size.width - width) / 2, y: size.height - height - 26, width: width, height: height))
            let sky = SetupMoon.frame(in: origin)
            let diameter = min(size.width * 0.5, size.height * 0.34)
            let moon = lerp(sky, CGRect(x: (size.width - diameter) / 2, y: size.height * 0.31 - diameter / 2,
                                        width: diameter, height: diameter))
            landscape.frame(width: ground.width, height: ground.height).position(x: ground.midX, y: ground.midY)
            MoonDust(fullness: fullness, loose: open, time: time)
                .frame(width: moon.width * MoonDust.reach, height: moon.height * MoonDust.reach)
                .position(x: moon.midX, y: moon.midY)
        }.accessibilityHidden(true)
    }

    private func lerp(_ a: CGRect, _ b: CGRect) -> CGRect {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * open }
        return CGRect(x: mix(a.minX, b.minX), y: mix(a.minY, b.minY), width: mix(a.width, b.width), height: mix(a.height, b.height))
    }
}

/// Where the moon rests above the trail.
enum SetupMoon {
    static func frame(in landscape: CGRect) -> CGRect {
        let side = landscape.height * 0.25
        return CGRect(x: landscape.minX + landscape.width * 0.37 - side / 2,
                      y: landscape.minY + landscape.height * 0.21 - side / 2, width: side, height: side)
    }
}
