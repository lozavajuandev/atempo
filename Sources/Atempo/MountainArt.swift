import SwiftUI

/// A single trail in normalized artwork coordinates, shared by the terrain and the walker.
enum AscentTrail {
    static let start = 0.16
    static let summit = 0.82

    /// How far the walker has climbed. With no planned length each step gets closer to the summit without reaching it.
    static func climbed(_ elapsed: Double, planned: Double) -> Double {
        let time = max(0, elapsed)
        return planned == 0 ? time / (time + 2700) : min(1, time / planned)
    }

    /// The time that brings the walker this far. The way back from `climbed`.
    static func elapsed(at progress: Double, planned: Double) -> Double {
        let part = min(1, max(0, progress))
        return planned == 0 ? 2700 * min(part, 0.99) / (1 - min(part, 0.99)) : planned * part
    }

    static func altitudeY(_ x: Double) -> Double {
        let t = (x - start) / (summit - start)
        if t < 0 { return 0.775 - 0.12 * t }
        if t > 1 {
            let descent = t - 1
            return 0.245 + 1.15 * (descent * descent / (descent + 0.055) + 0.008 * sin(48 * descent))
        }
        return 0.775 - 0.53 * t + 0.022 * sin(4 * .pi * t) + 0.006 * sin(10 * .pi * t)
    }
}

/// Rasterize the distant ridges and the stippled rock only once. Animation redraws just the hiker.
enum MountainLandscape {
    static let image: CGImage = {
        #if WIDGET_EXTENSION
        let width = 560, height = 280
        #else
        let width = 1440, height = 720
        #endif
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        var seed: UInt64 = 7129
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1
            return Double(seed >> 40) / 16777216
        }
        func smooth(_ x: Double) -> Double {
            let v = max(0, min(1, x))
            return v * v * (3 - 2 * v)
        }
        func crags(_ x: Double) -> Double {
            0.026 * sin(39*x) + 0.015 * sin(71*x) + 0.009 * sin(153*x)
                + 0.005 * sin(373*x) + 0.003 * cos(617*x)
        }
        for i in 0..<width {
            let x = Double(i) / Double(width)
            let trail = AscentTrail.altitudeY(x)
            let crest = trail + 0.0018 * sin(x * 238) + random() * 0.003
            let far = 0.57 - 0.22 * exp(-pow((x - 0.31) * 10, 2)) + crags(x)
            let near = 0.69 - 0.22 * exp(-pow((x - 0.49) * 12, 2)) + crags(1.4 * x + 7)
            let edge = smooth(x / 0.17) * smooth((1 - x) / 0.11)
            for j in 0..<height {
                let y = Double(j) / Double(height)
                let d = y - crest
                let noise = random()
                var light = 0.0
                if d >= 0 {
                    // Alternating folds follow the flank, with finer scree toward the ridgeline.
                    let u = x + d * 0.31 + 0.02 * sin(19*x + 7*d) + 0.006 * sin(53*x - 16*d)
                        + 0.003 * sin(110*x + 45*d) + 0.0015 * sin(245*x - 70*d)
                    let folds = 0.50 + 0.25 * sin(66*u) + 0.16 * sin(173*u + 5*d) + 0.09 * sin(359*u)
                    let rim = exp(-d * 68)
                    let strata = pow(max(0, cos(130 * d + 10 * sin(9 * x) + sin(31 * x))), 12)
                    let density = 0.09 + folds * 0.63 + rim * 0.28 + strata * 0.11
                    light = (0.018 + folds * 0.12 + rim * 0.3) * exp(-d * 4)
                    if noise < density {
                        light += (0.17 + random() * 0.79) * (0.29 + 0.71 * folds + rim * 0.5) * exp(-d * 3.9)
                    }
                    if d < 0.003 { light += 0.35 }
                } else {
                    let haze = exp(d * 10)
                    light = haze * (0.052 + noise * 0.06)
                    let grain = 0.18 + noise * noise * 1.85
                    if y > far { light += 0.13 * exp((far - y) * 14) * grain }
                    if y > near { light += 0.21 * exp((near - y) * 14) * grain }
                    if noise > 0.99955 { light += random() * 0.45 }
                }
                let a = min(1, light * edge * smooth((1 - y) / 0.17) * smooth(y / 0.12))
                let k = (j * width + i) * 4
                pixels[k] = UInt8(250 * a)
                pixels[k + 1] = UInt8(235 * a)
                pixels[k + 2] = UInt8(211 * a)
                pixels[k + 3] = UInt8(255 * a)
            }
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }()
}

struct MountainBackdrop: View {
    var body: some View {
        Image(decorative: MountainLandscape.image, scale: 2)
            .renderingMode(.template).resizable().foregroundStyle(AtempoTheme.rock)
    }
}

/// A low stone beside the trail, in the same frame as the hiker who rests on it.
struct RestStone: View {
    let x: Double
    let terrainSize: CGSize
    private static let grain: Path = {
        var seed: UInt64 = 4021, path = Path()
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1
            return Double(seed >> 40) / 16777216
        }
        for _ in 0..<2600 {
            let x = -36 + 46 * random(), y = 50 * random(), size = 0.35 + 0.4 * random()
            if random() < 0.26 + 0.6 * exp(-y / 2.2) + 0.4 * max(0, -x - 22) / 14 { path.addEllipse(in: CGRect(x: x, y: y, width: size, height: size)) }
        }
        return path
    }()

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 100
            func point(_ dx: Double, _ height: Double) -> CGPoint {
                let ground = (AscentTrail.altitudeY(x + dx * scale / terrainSize.width) - AscentTrail.altitudeY(x)) * terrainSize.height / scale
                return CGPoint(x: dx, y: ground - height)
            }
            context.translateBy(x: size.width / 2, y: size.width * 1.1)
            context.scaleBy(x: scale, y: scale)
            // It sinks a little into the slope and stays level on top.
            let top = point(-12, 22).y
            var stone = Path()
            stone.move(to: point(-34, -4))
            stone.addCurve(to: CGPoint(x: -20, y: top), control1: point(-35, 9), control2: CGPoint(x: -30, y: top))
            stone.addLine(to: CGPoint(x: -4, y: top + 1))
            stone.addCurve(to: point(7, -4), control1: CGPoint(x: 3, y: top + 2), control2: point(6, 6))
            stone.closeSubpath()
            context.fill(stone, with: .color(AtempoTheme.paper))
            context.fill(stone, with: .color(AtempoTheme.rock.opacity(0.32)))
            context.clip(to: stone)
            // The same grain as the mountain, darker under him.
            context.translateBy(x: 0, y: top)
            context.fill(Self.grain, with: .color(AtempoTheme.rock.opacity(0.62)))
        }.accessibilityHidden(true)
    }
}

/// Where each joint is, in hundredths of the hiker's width with the trail at his feet as zero.
/// One full cycle of both legs takes 2.5 in `elapsed` and covers 60 along the trail.
struct HikerPose {
    struct Leg { var knee = CGPoint.zero, ankle = CGPoint.zero, pitch = 0.0 }
    static let cycle = 2.5, distance = 60.0
    /// Each foot spends this part of the cycle on the ground.
    static let stance = 0.6
    static let thigh = 24.0, shin = 23.5

    private(set) var hip = CGPoint.zero, shoulder = CGPoint.zero
    private(set) var lean = 0.0, nod = 0.0, bounce = 0.0
    private(set) var near = Leg(), far = Leg()
    private(set) var elbow = CGPoint.zero, hand = CGPoint.zero
    private(set) var tip = CGPoint.zero, grip = CGPoint.zero

    init(elapsed: TimeInterval, pace: Double, seated: Double, ground: (Double) -> Double) {
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        let time = elapsed / Self.cycle, turn = time - floor(time)
        // He is lowest when both feet touch the ground.
        let dip = pace * cos(4 * .pi * turn), breath = seated * sin(elapsed * 1.3)
        let slope = atan2(ground(12) - ground(-12), 24)
        lean = mix(mix(0.1, 0.2, pace) - 0.16 * slope, 0.1, seated) + 0.018 * pace * sin(4 * .pi * turn)
        // Walking he watches the trail. Sitting down he looks up.
        nod = mix(0.02 - 0.03 * dip, -0.24, seated)
        bounce = 0.6 * pace * cos(4 * .pi * turn - 0.9)
        near = foot(turn, stand: 7, sit: 17, pace: pace, seated: seated, ground: ground)
        far = foot((turn + 0.5).truncatingRemainder(dividingBy: 1), stand: -6, sit: 10, pace: pace, seated: seated, ground: ground)
        // On a steep slope he bends his knees until the lower foot reaches the ground.
        let x = mix(-1 + 0.5 * pace, -13, seated), reach = Self.thigh + Self.shin - 0.6
        func lowest(_ ankle: CGPoint) -> Double { ankle.y - sqrt(max(0, reach * reach - pow(ankle.x - x, 2))) }
        let heights = [-49.5 + 1.6 * pace + 1.3 * dip, lowest(near.ankle), lowest(far.ankle)]
        let standing = heights.max()!, soft = standing + 1.2 * log(heights.reduce(0) { $0 + exp(($1 - standing) / 1.2) })
        hip = CGPoint(x: x, y: mix(soft, ground(-13) - 29, seated))
        near.knee = Self.joint(from: hip, to: near.ankle, Self.thigh, Self.shin, side: 1)
        far.knee = Self.joint(from: hip, to: far.ankle, Self.thigh, Self.shin, side: 1)
        shoulder = CGPoint(x: hip.x + 27 * sin(lean), y: hip.y - 27 * cos(lean) - 0.6 * breath)

        // The pole lands with the opposite foot and stays where it was planted.
        let swing = (turn + 0.5).truncatingRemainder(dividingBy: 1), arm = cos(2 * .pi * (swing - 0.04))
        let planted = Self.travel(swing, from: 25)
        let tipX = mix(mix(20, planted.x, pace), 20, seated)
        tip = CGPoint(x: tipX, y: ground(tipX) - 5 * pace * planted.lift * (1 - seated))
        hand = CGPoint(x: shoulder.x + mix(mix(14, 12.5 + 4.5 * arm, pace), 25, seated),
                       y: shoulder.y + mix(mix(18, 18.5 - 3 * arm, pace), 9.5 + 0.6 * breath, seated))
        elbow = Self.joint(from: shoulder, to: hand, 14, 13.5, side: -1)
        let rise = hypot(hand.x - tip.x, hand.y - tip.y), pole = max(56, rise + 4) / max(rise, 1)
        grip = CGPoint(x: tip.x + (hand.x - tip.x) * pole, y: tip.y + (hand.y - tip.y) * pole)
    }

    /// A planted foot moves back exactly as fast as he moves forward. Then it swings ahead without a jerk.
    static func travel(_ turn: Double, from ahead: Double) -> (x: Double, lift: Double) {
        let length = stance * distance
        if turn < stance { return (ahead - distance * turn, 0) }
        let q = (turn - stance) / (1 - stance), speed = -distance * (1 - stance)
        let h = q * q * (3 - 2 * q)
        return (ahead - length + length * h + speed * (q * (1 - q) * (1 - q) - q * q * (1 - q)), pow(sin(.pi * q), 1.2))
    }
    /// Toes up as the heel lands, flat under the body, then rolling off the toes.
    static func roll(_ turn: Double) -> Double {
        func ease(_ a: Double, _ b: Double) -> Double { let v = min(1, max(0, (turn - a) / (b - a))); return v * v * (3 - 2 * v) }
        return -0.3 * (1 - ease(0, 0.1)) + 0.75 * ease(0.34, 0.62) - 1.05 * ease(0.66, 0.95)
    }
    /// The joint between two bones. It bends forward for a knee and back for an elbow.
    static func joint(from a: CGPoint, to b: CGPoint, _ first: Double, _ second: Double, side: Double) -> CGPoint {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = min(hypot(dx, dy), first + second - 0.01), whole = max(hypot(dx, dy), 0.01)
        let along = (first * first - second * second + length * length) / (2 * length)
        let out = side * sqrt(max(0, first * first - along * along))
        return CGPoint(x: a.x + (dx * along + dy * out) / whole, y: a.y + (dy * along - dx * out) / whole)
    }

    private func foot(_ turn: Double, stand: Double, sit: Double, pace: Double, seated: Double, ground: (Double) -> Double) -> Leg {
        let step = Self.travel(turn, from: 19)
        let x = stand + (step.x - stand) * pace, foot = x + (sit - x) * seated, active = pace * (1 - seated)
        let slope = atan2(ground(foot + 4) - ground(foot - 4), 8), roll = Self.roll(turn) * active, pitch = slope + roll
        // Heel or ball of the foot, whichever is on the ground.
        let pivot = roll > 0 ? 7.0 : -3.5
        let ankle = CGPoint(x: foot + pivot * cos(slope) - pivot * cos(pitch) + 6 * sin(pitch),
                            y: ground(foot) + pivot * sin(slope) - pivot * sin(pitch) - 6 * cos(pitch) - 8 * step.lift * active)
        return Leg(ankle: ankle, pitch: pitch)
    }
}

/// Side view of the walker, in one flat color with a bright pack. His feet follow the same slope as the trail.
struct Hiker: View {
    let elapsed: TimeInterval
    let walking: Bool
    let x: Double
    let terrainSize: CGSize
    /// Standing at 0 and in full stride at 1. Follows `walking` unless a scene eases between them.
    var pace: Double? = nil
    /// Sits down on a `RestStone` at 1, looking up.
    var seated = 0.0

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 100
            // The painted crest starts a little under the trail, so his feet press into it.
            func ground(_ dx: Double) -> Double {
                (AscentTrail.altitudeY(x + dx * scale / terrainSize.width) - AscentTrail.altitudeY(x)) * terrainSize.height / scale + 1.6
            }
            context.translateBy(x: size.width / 2, y: size.width * 1.1)
            context.scaleBy(x: scale, y: scale)
            draw(HikerPose(elapsed: elapsed, pace: pace ?? (walking ? 1 : 0), seated: seated, ground: ground), in: context)
        }
    }

    private func draw(_ pose: HikerPose, in context: GraphicsContext) {
        let ink = AtempoTheme.ink
        func limb(_ a: CGPoint, _ b: CGPoint, _ ra: Double, _ rb: Double, _ color: Color, in context: GraphicsContext) {
            context.fill(HikerShape.limb(a, b, ra, rb), with: .color(color))
        }
        func leg(_ leg: HikerPose.Leg, _ color: Color) {
            limb(pose.hip, leg.knee, 6.4, 4.7, color, in: context)
            limb(leg.knee, leg.ankle, 4.7, 3.1, color, in: context)
            var foot = context
            foot.translateBy(x: leg.ankle.x, y: leg.ankle.y)
            foot.rotate(by: .radians(leg.pitch))
            limb(CGPoint(x: -0.6, y: 2.6), CGPoint(x: 6.6, y: 3.6), 3.4, 2.4, color, in: foot)
        }

        // The far leg is only a little quieter: enough to tell them apart.
        leg(pose.far, AtempoTheme.inkBehind)
        var torso = context
        torso.translateBy(x: pose.hip.x, y: pose.hip.y)
        torso.rotate(by: .radians(pose.lean))
        var pack = torso
        pack.translateBy(x: 0, y: pose.bounce)
        pack.fill(HikerShape.pack, with: .color(AtempoTheme.accent))
        leg(pose.near, ink)
        limb(CGPoint(x: 0, y: -1), CGPoint(x: 0.4, y: -23.2), 7.2, 7.6, ink, in: torso)

        // A little air instead of a neck.
        var head = torso
        head.translateBy(x: 3.2, y: -30)
        head.rotate(by: .radians(pose.nod - pose.lean * 0.6))
        head.fill(HikerShape.head, with: .color(ink))

        limb(pose.tip, pose.grip, 0.95, 0.95, AtempoTheme.rock, in: context)
        limb(pose.shoulder, pose.elbow, 3.2, 3.9, ink, in: context)
        limb(pose.elbow, pose.hand, 3.9, 2.8, ink, in: context)
    }
}

/// Where he stops for lunch. Same scale as the hiker, in a frame half as wide as his.
struct Campfire: View {
    let x: Double
    let terrainSize: CGSize
    var time = 0.0
    /// How much it has caught, from 0 to 1.
    var lit = 1.0
    /// How far in front of him it burns, in hundredths of his width.
    static let distance = 46.0

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 50
            let slope = atan2((AscentTrail.altitudeY(x + 0.004) - AscentTrail.altitudeY(x - 0.004)) * terrainSize.height, 0.008 * terrainSize.width)
            context.translateBy(x: size.width / 2, y: size.width * 0.8)
            context.scaleBy(x: scale, y: scale)
            // A drop with a hollow heart, so it still reads as fire at the size of a letter.
            func flame(_ width: Double, _ height: Double, _ pace: Double) -> Path {
                let sway = 1.5 * sin(time * pace), rise = (height + 1.5 * sin(time * pace * 1.7)) * lit, w = width * lit
                let tip = CGPoint(x: 1.5 + sway, y: -rise), foot = CGPoint(x: 0, y: 0)
                var path = Path()
                path.move(to: foot)
                path.addCurve(to: CGPoint(x: -w, y: -rise * 0.34), control1: CGPoint(x: -w * 0.6, y: 0), control2: CGPoint(x: -w, y: -rise * 0.14))
                path.addCurve(to: tip, control1: CGPoint(x: -w, y: -rise * 0.62), control2: CGPoint(x: -w * 0.1 + sway, y: -rise * 0.66))
                path.addCurve(to: CGPoint(x: w, y: -rise * 0.32), control1: CGPoint(x: w * 0.35 + sway * 0.5, y: -rise * 0.74), control2: CGPoint(x: w, y: -rise * 0.58))
                path.addCurve(to: foot, control1: CGPoint(x: w, y: -rise * 0.12), control2: CGPoint(x: w * 0.6, y: 0))
                return path
            }
            if lit > 0.02 {
                context.fill(flame(7.6, 25, 4.1), with: .color(AtempoTheme.accent))
                context.fill(flame(3.3, 10.5, 5.3), with: .color(AtempoTheme.paper))
            }
            context.rotate(by: .radians(slope))
            for side in [-1.0, 1] {
                context.fill(HikerShape.limb(CGPoint(x: -10 * side, y: 2.4), CGPoint(x: 9 * side, y: -1.4), 1.7, 1.5), with: .color(AtempoTheme.ink))
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// The parts that never bend. The pack starts at the hip and the head at the neck, both facing right.
private enum HikerShape {
    static let pack = Path(roundedRect: CGRect(x: -21, y: -30, width: 17, height: 25), cornerRadius: 6.5, style: .continuous)
    /// A face in the shade of a brimmed hat.
    static let head: Path = {
        var path = Path()
        path.addEllipse(in: CGRect(x: -4.6, y: -14, width: 11, height: 11.4))
        path.move(to: CGPoint(x: -6.6, y: -11.6))
        path.addCurve(to: CGPoint(x: 0.6, y: -21), control1: CGPoint(x: -6.6, y: -18), control2: CGPoint(x: -4, y: -21))
        path.addCurve(to: CGPoint(x: 7.8, y: -11.6), control1: CGPoint(x: 5.2, y: -21), control2: CGPoint(x: 7.8, y: -18))
        path.closeSubpath()
        path.addPath(limb(CGPoint(x: -11.6, y: -11), CGPoint(x: 13, y: -11.6), 1.5, 1.5))
        return path
    }()

    /// Two circles and everything between them.
    static func limb(_ a: CGPoint, _ b: CGPoint, _ ra: Double, _ rb: Double) -> Path {
        let along = atan2(b.y - a.y, b.x - a.x), length = max(hypot(b.x - a.x, b.y - a.y), 0.01)
        let open = acos(min(1, max(-1, (ra - rb) / length)))
        func arc(_ c: CGPoint, _ r: Double, _ from: Double, _ to: Double) -> [CGPoint] {
            (0...12).map { let t = from + (to - from) * Double($0) / 12; return CGPoint(x: c.x + r * cos(t), y: c.y + r * sin(t)) }
        }
        var path = Path()
        path.addLines(arc(a, ra, along + open, along + 2 * .pi - open) + arc(b, rb, along - open, along + open))
        path.closeSubpath()
        return path
    }
}
