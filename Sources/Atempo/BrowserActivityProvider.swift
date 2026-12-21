import AppKit
import AtempoCore

enum SupportedBrowser: String, CaseIterable, Identifiable, Codable {
    case safari = "com.apple.Safari"
    case chrome = "com.google.Chrome"
    case dia = "company.thebrowser.dia"
    var id: String { rawValue }
    var name: String { switch self { case .safari: return "Safari"; case .chrome: return "Chrome"; case .dia: return "Dia" } }
    var script: String {
        let tab = self == .safari ? "current tab" : "active tab"
        return """
        with timeout of 1 second
            tell application id "\(rawValue)"
                if (count of windows) is 0 then return ""
                return URL of \(tab) of front window
            end tell
        end timeout
        """
    }
}
struct BrowserResult: Sendable {
    var domain: String?
    var status: String
    var denied: Bool
    var unavailable = false
}

/// AppleScript executes on a single background queue; full URLs never leave this boundary.
final class BrowserActivityProvider: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Atempo.browser", qos: .utility)
    func query(_ browser: SupportedBrowser, completion: @escaping @Sendable (BrowserResult) -> Void) {
        queue.async {
            autoreleasepool {
                var error: NSDictionary?
                guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == browser.rawValue,
                      let script = NSAppleScript(source: browser.script) else {
                    completion(BrowserResult(domain: nil, status: "Unavailable — app time only", denied: false, unavailable: true))
                    return
                }
                let result = script.executeAndReturnError(&error)
                let code = (error?[NSAppleScript.errorNumber] as? NSNumber)?.intValue
                if let code {
                    completion(BrowserResult(domain: nil, status: code == -1743 ? "Permission denied — app time only" : "Unavailable — app time only", denied: code == -1743, unavailable: true))
                } else {
                    let host = result.stringValue.flatMap(ActivityIdentity.hostname)
                    completion(BrowserResult(domain: host, status: host == nil ? "No trackable website — app time only" : "Connected", denied: false))
                }
            }
        }
    }
}

/// A tab result is valid only during one uninterrupted period of eligible capture.
struct BrowserCapture {
    private(set) var browser: SupportedBrowser?
    private(set) var domain: String?
    private(set) var generation = 0

    mutating func update(foreground: ActivityIdentity?, preferences: Preferences, active: Bool) {
        let next = foreground.flatMap { app -> SupportedBrowser? in
            guard active, preferences.trackingEnabled, preferences.enabledBrowsers.contains(app.bundleID),
                  !RuleResolver.isExcluded(app, rules: preferences.rules) else { return nil }
            return SupportedBrowser(rawValue: app.bundleID)
        }
        guard next != browser else { return }
        invalidate()
        browser = next
    }

    mutating func invalidate() {
        generation += 1
        domain = nil
        browser = nil
    }

    mutating func accept(_ host: String?, generation: Int) -> Bool {
        guard browser != nil, self.generation == generation else { return false }
        domain = host
        return true
    }
}

/// A request is eligible for blocking independently of any permission to record time.
struct SiteCheck: Equatable {
    let browser: SupportedBrowser
    let session: UUID
    let generation: Int

    init?(front: String?, preferences p: Preferences, timer: PomodoroEngine, generation: Int) {
        guard p.sites.active(during: timer), let session = timer.session?.id,
              let id = front, let browser = SupportedBrowser(rawValue: id), p.sites.browsers.contains(id),
              !(p.blocking.enabled && p.blocking.app(id) != nil),
              !RuleResolver.isExcluded(ActivityIdentity(bundleID: id, appName: browser.name), rules: p.rules)
        else { return nil }
        self.browser = browser
        self.session = session
        self.generation = generation
    }
}

extension SupportedBrowser {
    /// A user action only. Never replace, close or navigate an existing tab.
    var newTabScript: String {
        let command: String
        switch self {
        case .safari: command = "set current tab to (make new tab at end of tabs)"
        case .chrome: command = "make new tab at end of tabs\nset active tab index to (count of tabs)"
        case .dia: command = "set freshTab to make new tab at end of tabs\nfocus freshTab"
        }
        return """
        with timeout of 1 second
            tell application id "\(rawValue)"
                if (count of windows) is 0 then return false
                tell front window
                    \(command)
                end tell
                return true
            end tell
        end timeout
        """
    }
}

extension BrowserActivityProvider {
    func newTab(in browser: SupportedBrowser, completion: @escaping @Sendable (Bool) -> Void) {
        queue.async {
            guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == browser.rawValue else {
                completion(false)
                return
            }
            var error: NSDictionary?
            let result = NSAppleScript(source: browser.newTabScript)?.executeAndReturnError(&error)
            completion(error == nil && result?.booleanValue == true)
        }
    }
}
