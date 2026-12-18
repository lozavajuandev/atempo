import Foundation

/// An app the person asked to pause. The name is kept so it can be shown after the app is removed.
public struct BlockedApp: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

/// Apps that pause during focus. Breaks, paused sessions and the time between sessions leave them alone.
public struct BlockList: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var apps: [BlockedApp]
    public init(enabled: Bool = false, apps: [BlockedApp] = []) { self.enabled = enabled; self.apps = apps }

    public func app(_ bundleID: String) -> BlockedApp? {
        apps.first { $0.id.caseInsensitiveCompare(bundleID) == .orderedSame }
    }
    public func active(during timer: PomodoroEngine) -> Bool {
        enabled && !apps.isEmpty && timer.phase == .running && timer.session?.kind == .focus
    }
    public mutating func toggle(_ app: BlockedApp) {
        if self.app(app.id) == nil { apps.append(app) }
        else { apps.removeAll { $0.id.caseInsensitiveCompare(app.id) == .orderedSame } }
    }
}

/// Decides when the pause covers the screen. The platform only carries out the answer.
///
/// Hiding the paused app makes the system bring another one forward. That change is not the person moving on,
/// so it keeps the pause in place. Choosing an allowed app later does end it.
public struct PauseGate: Equatable, Sendable {
    public enum Action: Equatable, Sendable { case none, cover(BlockedApp), hold, uncover }
    public static let settling: TimeInterval = 1.2

    public private(set) var app: BlockedApp?
    private var settled: TimeInterval = 0
    public init() {}

    public mutating func front(_ bundleID: String, in list: BlockList, during timer: PomodoroEngine,
                               at monotonic: TimeInterval) -> Action {
        guard list.active(during: timer) else { return end() }
        if let blocked = list.app(bundleID) {
            app = blocked
            settled = monotonic + Self.settling
            return .cover(blocked)
        }
        guard app != nil else { return .none }
        return monotonic < settled ? .hold : end()
    }

    /// The session paused or finished, or the person went back to it.
    @discardableResult public mutating func end() -> Action {
        defer { app = nil }
        return app == nil ? .none : .uncover
    }
}
