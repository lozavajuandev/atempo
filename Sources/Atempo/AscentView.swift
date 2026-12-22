import SwiftUI
import AtempoCore

extension AscentTrail {
    static func progress(_ timer: PomodoroEngine, at uptime: TimeInterval) -> Double {
        guard let session = timer.session else { return timer.nextKind == .focus ? 0 : 1 }
        return AscentTrail.climbed(timer.elapsed(at: uptime), planned: session.target)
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
                MountainBackdrop()
                // His stride is slow, so more frames would only use more power.
                TimelineView(.animation(minimumInterval: compact ? 1.0 / 15 : 1.0 / 20, paused: !animate)) { _ in
                    let now = ProcessInfo.processInfo.systemUptime
                    let progress = AscentTrail.progress(timer, at: now)
                    let x = AscentTrail.start + progress * (AscentTrail.summit - AscentTrail.start)
                    let height = min(h * 0.23, compact ? 26 : 50)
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
