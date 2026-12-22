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
    private(set) var farElbow = CGPoint.zero, farHand = CGPoint.zero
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
        farHand = CGPoint(x: shoulder.x + mix(mix(6, 4.5 - 10 * arm, pace), 20, seated),
                          y: shoulder.y + mix(mix(25, 24.5 - 1.5 * arm * arm, pace), 17 + 0.6 * breath, seated))
        farElbow = Self.joint(from: shoulder, to: farHand, 14, 13.5, side: -1)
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

/// Side view of the walker. His feet follow the same slope as the trail and his clothes share its grain.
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
            // The painted crest starts a little under the trail, so his boots press into it.
            func ground(_ dx: Double) -> Double {
                (AscentTrail.altitudeY(x + dx * scale / terrainSize.width) - AscentTrail.altitudeY(x)) * terrainSize.height / scale + 1.6
            }
            context.translateBy(x: size.width / 2, y: size.width * 1.1)
            context.scaleBy(x: scale, y: scale)
            let pose = HikerPose(elapsed: elapsed, pace: pace ?? (walking ? 1 : 0), seated: seated, ground: ground)
            // Seams and grain only blur a hiker the size of an icon.
            draw(pose, in: context, detailed: size.width >= 34)
        }
    }

    private func draw(_ pose: HikerPose, in context: GraphicsContext, detailed: Bool) {
        let jacket = AtempoTheme.accent, trousers = AtempoTheme.ink, pack = AtempoTheme.focus
        let shade = Color.black
        func limb(_ a: CGPoint, _ b: CGPoint, _ ra: Double, _ rb: Double, _ color: Color, in context: GraphicsContext) {
            context.fill(HikerShape.limb(a, b, ra, rb), with: .color(color))
        }
        func leg(_ leg: HikerPose.Leg, _ cloth: Color, quiet: Bool = false) {
            var boot = context
            boot.translateBy(x: leg.ankle.x, y: leg.ankle.y)
            boot.rotate(by: .radians(leg.pitch))
            boot.fill(HikerShape.boot, with: .color(AtempoTheme.amber))
            if quiet { boot.fill(HikerShape.boot, with: .color(cloth.opacity(0.6))) }
            boot.fill(HikerShape.sole, with: .color(quiet ? cloth : trousers))
            // The trousers end just above the boot.
            let hem = CGPoint(x: leg.ankle.x + (leg.knee.x - leg.ankle.x) * 0.1, y: leg.ankle.y + (leg.knee.y - leg.ankle.y) * 0.1)
            limb(pose.hip, leg.knee, 7, 4.8, cloth, in: context)
            limb(leg.knee, hem, 4.8, 3.8, cloth, in: context)
        }

        // The far side is quieter, so both legs read apart.
        for (a, b, ra, rb) in [(pose.shoulder, pose.farElbow, 4.6, 3.8), (pose.farElbow, pose.farHand, 3.8, 3)] {
            limb(a, b, ra, rb, jacket, in: context)
            context.fill(HikerShape.limb(a, b, ra, rb), with: .color(shade.opacity(0.32)))
        }
        context.fill(Path(ellipseIn: CGRect(x: pose.farHand.x - 2.7, y: pose.farHand.y - 2.7, width: 5.4, height: 5.4)), with: .color(AtempoTheme.skin))
        leg(pose.far, AtempoTheme.muted, quiet: true)

        var torso = context
        torso.translateBy(x: pose.hip.x, y: pose.hip.y)
        torso.rotate(by: .radians(pose.lean))
        var bag = torso
        bag.translateBy(x: 0, y: pose.bounce)
        bag.fill(HikerShape.roll, with: .color(jacket))
        if detailed {
            bag.stroke(Path(ellipseIn: CGRect(x: -17.2, y: -3.2, width: 5.4, height: 5.4)), with: .color(shade.opacity(0.35)), lineWidth: 1)
        }
        bag.fill(HikerShape.pack, with: .color(pack))
        if detailed { grain(HikerShape.pack, in: bag) }
        bag.fill(HikerShape.lid, with: .color(pack))
        bag.fill(HikerShape.lid, with: .color(shade.opacity(0.22)))
        if detailed {
            bag.stroke(HikerShape.straps, with: .color(AtempoTheme.backpack.opacity(0.85)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }

        leg(pose.near, trousers)

        torso.fill(HikerShape.jacket, with: .color(jacket))
        if detailed { grain(HikerShape.jacket, in: torso) }
        torso.stroke(HikerShape.strap, with: .color(pack), style: StrokeStyle(lineWidth: 3, lineCap: .round))

        var head = torso
        head.translateBy(x: 3.2, y: -30)
        head.rotate(by: .radians(pose.nod - pose.lean * 0.6))
        head.fill(HikerShape.neck, with: .color(AtempoTheme.skin))
        head.fill(HikerShape.neck, with: .color(shade.opacity(0.18)))
        head.fill(HikerShape.face, with: .color(AtempoTheme.skin))
        head.fill(HikerShape.hair, with: .color(AtempoTheme.hair))
        head.fill(HikerShape.crown, with: .color(trousers))
        head.fill(HikerShape.band, with: .color(jacket))
        head.fill(HikerShape.brim, with: .color(trousers))
        torso.fill(HikerShape.collar, with: .color(jacket))
        torso.fill(HikerShape.collar, with: .color(shade.opacity(0.16)))

        let dx = pose.grip.x - pose.tip.x, dy = pose.grip.y - pose.tip.y
        func along(_ part: Double, _ out: Double = 0) -> CGPoint { CGPoint(x: pose.tip.x + dx * part - dy * out, y: pose.tip.y + dy * part + dx * out) }
        limb(pose.tip, pose.grip, 0.8, 1.1, AtempoTheme.rock, in: context)
        limb(along(0.84), pose.grip, 1.5, 1.7, AtempoTheme.rock, in: context)
        limb(along(0.09, -0.045), along(0.09, 0.045), 0.7, 0.7, AtempoTheme.rock, in: context)

        // A darker edge keeps the arm apart from the jacket.
        limb(pose.shoulder, pose.elbow, 6.1, 5, jacket, in: context)
        context.fill(HikerShape.limb(pose.shoulder, pose.elbow, 6.1, 5), with: .color(shade.opacity(0.3)))
        limb(pose.elbow, pose.hand, 4.1, 3.1, jacket, in: context)
        limb(pose.shoulder, pose.elbow, 5, 4, jacket, in: context)
        context.fill(Path(ellipseIn: CGRect(x: pose.hand.x - 3, y: pose.hand.y - 3, width: 6, height: 6)), with: .color(AtempoTheme.skin))
    }

    /// The mountain's stipple, denser on the side away from the light.
    private func grain(_ shape: Path, in context: GraphicsContext) {
        var inner = context
        inner.clip(to: shape)
        inner.fill(HikerShape.grain, with: .color(.black.opacity(0.3)))
    }
}

/// The parts that never bend. The torso starts at the hip and the head at the neck, both facing right.
private enum HikerShape {
    static let jacket = smooth([(-7.6, 5), (0, 6.4), (8, 4.6), (8.6, -6), (9, -17), (6.8, -25.5), (2.5, -29.5), (-3.5, -29.4), (-7, -25), (-7.4, -12)])
    static let collar = smooth([(-3.6, -27.6), (2, -26.6), (7.4, -28), (7.6, -31.6), (2.4, -31), (-3, -33)])
    static let pack = smooth([(-6.5, -2), (-14, -0.6), (-20.6, -3), (-22.6, -12), (-20.8, -23), (-17.4, -29.4), (-10, -30.6), (-6, -28), (-5.4, -14)])
    static let lid = smooth([(-5.4, -27), (-13, -26), (-21, -25.4), (-21.4, -30), (-16.6, -34.4), (-9.4, -35), (-5, -32)])
    static let roll = Path(ellipseIn: CGRect(x: -19.6, y: -5.6, width: 10.2, height: 10.2))
    static let straps: Path = {
        var path = Path()
        path.move(to: CGPoint(x: -21, y: -15)); path.addQuadCurve(to: CGPoint(x: -8, y: -14), control: CGPoint(x: -14, y: -12.6))
        path.move(to: CGPoint(x: -14.6, y: -27)); path.addLine(to: CGPoint(x: -14.8, y: -20))
        return path
    }()
    static let strap: Path = {
        var path = Path()
        path.move(to: CGPoint(x: -4.6, y: -27.6))
        path.addCurve(to: CGPoint(x: -6, y: -8), control1: CGPoint(x: 7.5, y: -28), control2: CGPoint(x: 5.6, y: -11))
        return path
    }()
    static let neck = limb(CGPoint(x: -0.6, y: 2), CGPoint(x: 0.8, y: -7), 3.6, 3.4)
    static let face = smooth([(6.2, -14), (7.4, -10.6), (9.8, -7.6), (7.8, -6.2), (7.6, -3.8), (5.4, -1.4), (0.6, -2.6), (-3.6, -5), (-6, -11), (-3, -17), (3, -18)])
    static let hair = smooth([(1.4, -13), (1, -9.4), (-1.4, -6.4), (-3.6, -3.4), (-6.4, -5.6), (-7.6, -11), (-6, -15.6), (0, -16)])
    static let crown = smooth([(-7.4, -13.4), (-6.8, -19), (-3.6, -22.6), (1.4, -22.2), (4.6, -22), (7, -18), (7.2, -13.8), (0, -12.6)])
    static let band = smooth([(-7.7, -13), (-7.5, -15.8), (0, -15.4), (7.4, -16.2), (7.4, -13.4), (0, -12.4)])
    static let brim = smooth([(-12.6, -10.6), (-6, -13.2), (1, -13.6), (8, -14), (14, -12.4), (8, -11.6), (0, -11.2), (-7, -10.8)])
    static let boot = smooth([(-3.7, -5), (3.6, -5), (4.2, -1), (8.6, 1), (10.4, 4), (9.6, 5.4), (2, 5.2), (-4.4, 5.2), (-4.6, 1)])
    static let sole = Path(roundedRect: CGRect(x: -5, y: 4.2, width: 15.4, height: 2), cornerRadius: 1)
    static let grain: Path = {
        var seed: UInt64 = 977, path = Path()
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1
            return Double(seed >> 40) / 16777216
        }
        for _ in 0..<1300 {
            let x = -24 + 34 * random(), y = -36 + 43 * random(), size = 0.4 + 0.4 * random()
            // Light falls from the summit, so the back and the lower edge of each part stay darker.
            let part = x < -6.5 ? (x + 23) / 17 : (x + 7) / 16
            guard random() > 0.12 + 0.95 * part - 0.25 * (y + 30) / 36 else { continue }
            path.addEllipse(in: CGRect(x: x, y: y, width: size, height: size))
        }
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
    /// A closed curve through every point.
    static func smooth(_ points: [(Double, Double)]) -> Path {
        let p = points.map { CGPoint(x: $0.0, y: $0.1) }, n = p.count
        var path = Path()
        path.move(to: p[0])
        for i in 0..<n {
            let a = p[(i + n - 1) % n], b = p[i], c = p[(i + 1) % n], d = p[(i + 2) % n]
            path.addCurve(to: c, control1: CGPoint(x: b.x + (c.x - a.x) / 6, y: b.y + (c.y - a.y) / 6),
                          control2: CGPoint(x: c.x - (d.x - b.x) / 6, y: c.y - (d.y - b.y) / 6))
        }
        path.closeSubpath()
        return path
    }
}
