import AppKit
import SwiftUI

struct ApplicationChoice: Identifiable {
    var id: String
    var name: String
}

@MainActor final class AppIconProvider: ObservableObject {
    static let shared = AppIconProvider()
    struct Presentation { var icon: NSImage?; var name: String? }
    @Published private(set) var revision = 0
    private var cache: [String: Presentation] = [:]
    private var observers: [NSObjectProtocol] = []

    init() {
        let workspace = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(workspace.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.invalidate() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
            object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.invalidate() } })
    }

    func invalidate() { cache.removeAll(); revision += 1 }

    /// Called by a view task, never by the render body. Icons stay in memory only.
    func presentation(for bundleID: String) -> Presentation {
        let key = bundleID.lowercased()
        if let cached = cache[key] { return cached }
        let running = NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier?.lowercased() == key }
        let url = running?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        let value: Presentation
        if let url {
            value = Presentation(icon: NSWorkspace.shared.icon(forFile: url.path),
                name: Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ??
                    url.deletingPathExtension().lastPathComponent)
        } else { value = Presentation(icon: nil, name: nil) }
        cache[key] = value
        return value
    }
}

struct AppIdentityView: View {
    var bundleID: String
    var name: String
    var iconOnly = false
    var size: CGFloat = 24
    @ObservedObject private var provider = AppIconProvider.shared
    @State private var presentation: AppIconProvider.Presentation?
    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let icon = presentation?.icon {
                    Image(nsImage: icon).resizable().interpolation(.high)
                } else { Image(systemName: "app").resizable().scaledToFit().foregroundStyle(AtempoTheme.muted).padding(3) }
            }.frame(width: size, height: size).accessibilityHidden(true)
            if !iconOnly {
                Text(name == bundleID ? (presentation?.name ?? name) : name).lineLimit(1).help(name)
            }
        }
        .task(id: "\(bundleID):\(provider.revision)") { presentation = provider.presentation(for: bundleID) }
    }
}
