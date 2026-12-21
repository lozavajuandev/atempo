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

/// Voluntary website pauses have separate consent from app blocking and activity tracking.
public struct SiteBlockList: Codable, Equatable, Sendable {
    public var enabled = false
    public var browsers: Set<String> = []
    public private(set) var domains: [String] = []

    public init() {}

    /// Accept pasted links but keep only a canonical DNS name. Reject ambiguous inputs.
    public static func domain(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = text.contains("://") ? text : "https://" + text
        guard !text.contains("\\"), let url = URL(string: address),
              url.user == nil, url.password == nil,
              var host = ActivityIdentity.hostname(from: address) else { return nil }
        if host.hasSuffix(".") { host.removeLast() }
        guard !host.hasPrefix("www.") else { return nil }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, host.utf8.count <= 253, labels.allSatisfy({ label in
            (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-" &&
                label.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
        }) else { return nil }
        return host
    }

    @discardableResult public mutating func add(_ input: String) -> Bool {
        guard let domain = Self.domain(input), !domains.contains(domain) else { return false }
        domains.append(domain)
        return true
    }

    public mutating func remove(_ domain: String) { domains.removeAll { $0 == domain } }

    public func active(during timer: PomodoroEngine) -> Bool {
        enabled && !domains.isEmpty && !browsers.isEmpty && timer.phase == .running && timer.session?.kind == .focus
    }

    /// Return the saved rule, never the visited subdomain. Match only across a DNS label boundary.
    public func match(_ host: String) -> String? {
        var name = host.lowercased()
        if name.hasSuffix(".") { name.removeLast() }
        return domains.first { name == $0 || name.hasSuffix("." + $0) }
    }
}
