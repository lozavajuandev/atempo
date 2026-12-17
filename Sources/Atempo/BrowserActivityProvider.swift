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
}

/// AppleScript executes on a single background queue; full URLs never leave this boundary.
final class BrowserActivityProvider: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Atempo.browser", qos: .utility)
    func query(_ browser: SupportedBrowser, completion: @escaping @Sendable (BrowserResult) -> Void) {
        queue.async {
            autoreleasepool {
                var error: NSDictionary?
                let script = NSAppleScript(source: browser.script)
                let result = script?.executeAndReturnError(&error)
                let code = (error?[NSAppleScript.errorNumber] as? NSNumber)?.intValue
                if let code {
                    completion(BrowserResult(domain: nil, status: code == -1743 ? "Permission denied — app time only" : "Unavailable — app time only", denied: code == -1743))
                } else {
                    let host = result?.stringValue.flatMap(ActivityIdentity.hostname)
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
