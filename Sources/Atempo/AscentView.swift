import SwiftUI
import AtempoCore

extension AscentTrail {
    static func progress(_ timer: PomodoroEngine, at uptime: TimeInterval) -> Double {
        guard let session = timer.session else { return timer.nextKind == .focus ? 0 : 1 }
        return min(1, max(0, timer.elapsed(at: uptime) / session.plannedDuration))
    }
}

struct AscentView: View {
    let timer: PomodoroEngine
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var visible = false

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width * (compact ? 0.56 : 0.65)
            let h = min(geometry.size.height, w * 0.56)
            let animate = visible && timer.phase == .running && !reduceMotion && (compact || phase == .active)
            ZStack {
                Image(decorative: MountainLandscape.image, scale: 2).resizable()
                TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animate)) { _ in
                    let now = ProcessInfo.processInfo.systemUptime
                    let progress = AscentTrail.progress(timer, at: now)
                    let x = AscentTrail.start + progress * (AscentTrail.summit - AscentTrail.start)
                    let height = min(h * 0.19, compact ? 21 : 36)
                    Hiker(elapsed: timer.elapsed(at: now), walking: animate && progress < 1,
                          x: x, terrainSize: CGSize(width: w, height: h))
                        .frame(width: height, height: height * 1.2)
                        .position(x: w * x, y: h * AscentTrail.altitudeY(x) - height * 0.5)
                }
            }
            .frame(width: w, height: h)
            .position(x: geometry.size.width - w / 2, y: geometry.size.height / 2)
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
