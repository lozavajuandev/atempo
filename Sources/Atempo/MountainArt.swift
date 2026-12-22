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

/// Side view in body-height units. The feet sample the same slope as the trail.
struct Hiker: View {
    let elapsed: TimeInterval
    let walking: Bool
    let x: Double
    let terrainSize: CGSize

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 100
            context.translateBy(x: size.width / 2, y: size.width * 1.1)
            context.scaleBy(x: scale, y: scale)
            let phase = walking ? elapsed * .pi / 1.25 : 0.0
            let stride = walking ? cos(phase) : 0.42
            let step = walking ? sin(phase) : 0.0
            let hip = CGPoint(x: -2, y: walking ? -44 - 2.5 * step * step : -47)
            let shoulder = CGPoint(x: walking ? 6 : 2, y: hip.y - 31)
            let light = AtempoTheme.ink
            let shade = AtempoTheme.accent
            let dark = AtempoTheme.backpack
            func line(_ a: CGPoint, _ b: CGPoint, _ width: CGFloat, _ color: Color) {
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            func foot(_ side: Double) -> CGPoint {
                let dx = side * 15 * stride
                let slope = AscentTrail.altitudeY(x + dx * scale / terrainSize.width) - AscentTrail.altitudeY(x)
                return CGPoint(x: dx, y: slope * terrainSize.height / scale - 2 - max(0, -side * step) * 9)
            }
            func leg(_ side: Double, _ tint: Color) {
                let ankle = foot(side)
                let dx = ankle.x - hip.x, dy = ankle.y - hip.y
                let distance = hypot(dx, dy)
                let bend = sqrt(max(0, 23 * 23 - distance * distance / 4)) / distance
                let knee = CGPoint(x: hip.x + dx / 2 + dy * bend, y: hip.y + dy / 2 - dx * bend)
                line(hip, knee, 9, tint)
                line(knee, ankle, 6.2, tint)
                line(ankle, CGPoint(x: ankle.x + 6, y: ankle.y - 1), 5, tint)
            }
            let hand = CGPoint(x: shoulder.x + 13 - 9 * stride, y: shoulder.y + 22 - 4 * step)
            let elbow = CGPoint(x: shoulder.x - 3 - 7 * stride, y: shoulder.y + 17)
            let poleX = hand.x - 4
            let ground = AscentTrail.altitudeY(x + poleX * scale / terrainSize.width) - AscentTrail.altitudeY(x)
            line(CGPoint(x: hand.x + 1, y: hand.y - 4),
                 CGPoint(x: poleX, y: ground * terrainSize.height / scale), 2.3, light)
            leg(-1, shade.opacity(0.68))
            leg(1, light)
            line(CGPoint(x: shoulder.x - 11, y: shoulder.y + 2), CGPoint(x: hip.x - 10, y: hip.y - 7), 14, shade)
            line(hip, shoulder, 18, light)
            line(CGPoint(x: hip.x - 2, y: hip.y), CGPoint(x: shoulder.x - 2, y: shoulder.y), 12, dark)
            line(CGPoint(x: hip.x + 1, y: hip.y), CGPoint(x: shoulder.x + 1, y: shoulder.y), 10, shade)
            line(shoulder, elbow, 9, dark)
            line(shoulder, elbow, 6, shade)
            line(elbow, hand, 5.5, light)
            let head = CGPoint(x: shoulder.x + 3, y: shoulder.y - 14)
            context.fill(Path(ellipseIn: CGRect(x: head.x - 7, y: head.y - 8, width: 14, height: 17)),
                         with: .color(light))
        }
    }
}
