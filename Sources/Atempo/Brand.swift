import SwiftUI
import AppKit
import AVFoundation
import CoreImage
import AtempoCore

extension AtempoTheme {
    static func heading(_ size: CGFloat) -> Font { .system(size: size, weight: .regular, design: .serif) }
    static let dataPalette = [accent, focus, violet, amber, pink, cyan]
    static func categoryColor(_ name: String) -> Color {
        switch ActivityCategory(rawValue: name) {
        case .work: return accent
        case .communication: return amber
        case .learning: return violet
        case .entertainment: return pink
        case .other: return cyan
        case .uncategorized, .none: return muted
        }
    }
    static func dataColor(_ id: String) -> Color {
        // A stable mapping, unlike Swift's randomly seeded Hasher.
        let hash = id.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return dataPalette[Int(hash % UInt64(dataPalette.count))]
    }
}

struct AtempoMark: View {
    private static func rays(in size: CGSize, divisions: Int) -> Path {
        let width = size.width
        let center = CGPoint(x: width / 2, y: size.height / 2 + width * 0.225)
        return Path { path in
            for index in 0...divisions {
                let angle = CGFloat(index) * .pi / CGFloat(divisions)
                func point(_ radius: CGFloat) -> CGPoint {
                    CGPoint(x: center.x + cos(angle) * radius, y: center.y - sin(angle) * radius)
                }
                path.move(to: point(width * 0.14))
                path.addLine(to: point(width * 0.47))
            }
        }
    }

    // Match the small Dock icon's ray count and let macOS tint the template.
    static let menuImage: NSImage = {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setStrokeColor(NSColor.black.cgColor)
            context.setLineWidth(1.25)
            context.addPath(rays(in: rect.size, divisions: 12).cgPath)
            context.strokePath()
            return true
        }
        image.isTemplate = true
        return image
    }()

    var body: some View {
        GeometryReader { geometry in
            Self.rays(in: geometry.size, divisions: 24).stroke(lineWidth: geometry.size.width * 0.023)
        }.accessibilityHidden(true)
    }
}

/// Decode the artwork once. The timer can update without rebuilding its background.
struct QuietLandscape: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    private static let breeze = Bundle.main.url(forResource: "OliveBreeze", withExtension: "mp4")
    private static let illustration = Bundle.main.url(forResource: "Olive", withExtension: "webp")
        .flatMap { NSImage(contentsOf: $0) }
    private static let daylight: NSImage? = {
        guard let image = illustration, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let ink = OliveInk.render(CIImage(cgImage: cg))
        guard let rendered = OliveInk.context.createCGImage(ink, from: ink.extent) else { return nil }
        return NSImage(cgImage: rendered, size: image.size)
    }()

    var body: some View {
        GeometryReader { geometry in
            if let image = scheme == .light ? Self.daylight : Self.illustration {
                Image(nsImage: image).resizable().scaledToFit()
                    .overlay {
                        if !reduceMotion, let url = Self.breeze {
                            // The video covers only the crown in the original 1860 × 845 artwork.
                            GeometryReader { art in
                                let x = art.size.width / 1860
                                let y = art.size.height / 845
                                OliveBreeze(url: url, active: scenePhase == .active, light: scheme == .light)
                                    .id(scheme)
                                    .frame(width: 1040 * x, height: 416 * y)
                                    .mask(edgeFade(.horizontal, inset: 0.02))
                                    .mask(edgeFade(.vertical, inset: 0.05))
                                    .offset(x: 790 * x, y: 90 * y)
                            }
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .trailing)
                    .mask(LinearGradient(colors: [.clear, .black], startPoint: UnitPoint(x: 0.28, y: 0.5),
                                         endPoint: UnitPoint(x: 0.60, y: 0.5)))
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                                 .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .opacity(0.86)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }

    private func edgeFade(_ axis: Axis, inset: CGFloat) -> LinearGradient {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: inset),
                               .init(color: .black, location: 1 - inset), .init(color: .clear, location: 1)],
                       startPoint: axis == .horizontal ? .leading : .top,
                       endPoint: axis == .horizontal ? .trailing : .bottom)
    }
}

// Match the still and the moving canopy before the movie reaches its separate AVPlayerLayer.
enum OliveInk {
    static let context = CIContext()
    static func render(_ image: CIImage) -> CIImage {
        // Map the original luminance to warm ink on the same paper as the timer.
        let luma = CIVector(x: -0.24, y: -0.81, z: -0.08, w: 0)
        return image.applyingFilter("CILinearToSRGBToneCurve")
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": luma, "inputGVector": luma, "inputBVector": luma,
                "inputBiasVector": CIVector(x: 1.04, y: 1.028, z: 1.001, w: 0)
            ])
            .applyingFilter("CISRGBToneCurveToLinear")
    }
}

private struct OliveBreeze: NSViewRepresentable {
    let url: URL
    let active: Bool
    let light: Bool

    final class Coordinator {
        let player = AVQueuePlayer()
        let loop: AVPlayerLooper

        init(url: URL, light: Bool) {
            let item = AVPlayerItem(url: url)
            if light {
                item.videoComposition = AVVideoComposition(asset: item.asset) { request in
                    request.finish(with: OliveInk.render(request.sourceImage), context: OliveInk.context)
                }
            }
            loop = AVPlayerLooper(player: player, templateItem: item)
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(url: url, light: light) }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let video = AVPlayerLayer(player: context.coordinator.player)
        video.videoGravity = .resize
        view.layer = video
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        let player = context.coordinator.player
        if active && player.rate == 0 { player.play() }
        if !active { player.pause() }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.player.pause()
        coordinator.loop.disableLooping()
        (view.layer as? AVPlayerLayer)?.player = nil
        coordinator.player.removeAllItems()
    }
}

struct BrandedActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 21).padding(.vertical, 10)
            .foregroundStyle(AtempoTheme.onAccent)
            .background(AtempoTheme.ink.opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.45),
                        in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
    }
}
