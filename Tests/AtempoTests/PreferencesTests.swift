import XCTest
import AtempoCore
@testable import Atempo

final class PreferencesTests: XCTestCase {
    func testLegacyPreferencesPreserveEveryExistingChoice() throws {
        let data = Data("{\"timer\":{\"focus\":3000,\"shortBreak\":600,\"longBreak\":1200},\"idleMinutes\":9,\"soundEnabled\":true,\"trackingEnabled\":true,\"onboardingCompleted\":true,\"enabledBrowsers\":[\"com.apple.Safari\"],\"rules\":[]}".utf8)
        let settings = try JSONDecoder().decode(Preferences.self, from: data)
        XCTAssertEqual(settings.schemaVersion, 2)
        XCTAssertEqual(settings.lunchMinutes, 60); XCTAssertEqual(settings.afkMinutes, 15)
        XCTAssertFalse(settings.work.enabled); XCTAssertNil(settings.workSkipped)
        XCTAssertEqual(settings.appearance, .system)
        XCTAssertTrue(settings.showInDock)
        XCTAssertEqual(settings.desktopWidget, .off)
        XCTAssertEqual(settings.timer.focus, 3000); XCTAssertEqual(settings.timer.shortBreak, 600)
        XCTAssertEqual(settings.timer.longBreak, 1200); XCTAssertEqual(settings.idleMinutes, 9)
        XCTAssertTrue(settings.soundEnabled); XCTAssertTrue(settings.trackingEnabled); XCTAssertTrue(settings.onboardingCompleted)
        XCTAssertEqual(settings.enabledBrowsers, ["com.apple.Safari"])
        XCTAssertTrue(settings.profiles.isEmpty); XCTAssertNil(settings.selectedProfileID)
        var withRules = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let rule = TrackingRule(kind: .domain, value: "example.com", category: .learning, excluded: true)
        withRules["rules"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode([rule]))
        let migrated = try JSONDecoder().decode(Preferences.self, from: JSONSerialization.data(withJSONObject: withRules))
        XCTAssertEqual(migrated.rules, [rule])
    }
    func testThemeRoundTripAndSystemOverride() throws {
        for mode in Appearance.allCases {
            var settings = Preferences()
            settings.appearance = mode
            let copy = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(settings))
            XCTAssertEqual(copy.appearance, mode)
        }
        XCTAssertNil(Appearance.system.scheme)
        XCTAssertEqual(Appearance.light.scheme, .light)
        XCTAssertEqual(Appearance.dark.scheme, .dark)
    }

    func testMenuOnlyAndDesktopTimerRoundTrip() throws {
        var settings = Preferences()
        settings.showInDock = false
        settings.desktopWidget = .medium
        let copy = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(copy.showInDock)
        XCTAssertEqual(copy.desktopWidget, .medium)
    }

    func testProfileRoundTripKeepsSelectionAndCustomTimer() throws {
        var settings = Preferences()
        let profile = FocusProfile(name: "Reading", timer: TimerConfiguration(focus: 3000))
        settings.profiles = [profile]; settings.selectedProfileID = profile.id
        let recovered = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(recovered.profiles, [profile]); XCTAssertEqual(recovered.selectedProfileID, profile.id)
        XCTAssertEqual(recovered.timerConfiguration.focus, 3000); XCTAssertEqual(recovered.timer.focus, 1500)
    }
    func testMissingFieldsDefaultButCorruptionAndFutureVersionsThrow() throws {
        let settings = try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8))
        XCTAssertFalse(settings.trackingEnabled); XCTAssertEqual(settings.timer.focus, 1500)
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: Data("{\"schemaVersion\":99}".utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: Data("{\"lunchMinutes\":0}".utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: Data("{\"afkMinutes\":0}".utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: Data("{\"trackingEnabled\":\"yes\"}".utf8)))
        var nights = Preferences(); nights.work = WorkSchedule(enabled: true, days: [2: WorkHours(start: 1320, end: 360)]); nights.workSkipped = Date(timeIntervalSince1970: 1_700_000_000)
        let kept = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(nights))
        XCTAssertEqual(kept.work, nights.work); XCTAssertEqual(kept.workSkipped, nights.workSkipped)
        nights.work.days = [9: WorkHours()]
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(nights)))
        var invalid = Preferences(); invalid.profiles = [FocusProfile(name: "")]
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(invalid)))
    }
}

final class BrowserCaptureTests: XCTestCase {
    private let safari = ActivityIdentity(bundleID: SupportedBrowser.safari.rawValue, appName: "Safari")

    func testQueriesRequireOptInAndRespectAppExclusion() {
        var capture = BrowserCapture()
        var preferences = Preferences()
        preferences.trackingEnabled = true
        capture.update(foreground: safari, preferences: preferences, active: true)
        XCTAssertNil(capture.browser)
        preferences.enabledBrowsers.insert(safari.bundleID)
        capture.update(foreground: safari, preferences: preferences, active: true)
        XCTAssertEqual(capture.browser, .safari)
        let pending = capture.generation
        preferences.rules = [TrackingRule(kind: .app, value: safari.bundleID, category: .work, excluded: true)]
        capture.update(foreground: safari, preferences: preferences, active: true)
        XCTAssertNil(capture.browser)
        XCTAssertFalse(capture.accept("old.example", generation: pending))
        XCTAssertNil(capture.domain)
    }

    func testSwitchingBrowsersAndDisablingDetailsInvalidatePreviousTab() {
        var capture = BrowserCapture()
        var preferences = Preferences()
        let chrome = ActivityIdentity(bundleID: SupportedBrowser.chrome.rawValue, appName: "Chrome")
        preferences.enabledBrowsers = [safari.bundleID, chrome.bundleID]
        preferences.trackingEnabled = true
        capture.update(foreground: safari, preferences: preferences, active: true)
        let pending = capture.generation
        capture.update(foreground: chrome, preferences: preferences, active: true)
        XCTAssertFalse(capture.accept("safari.example", generation: pending))
        XCTAssertTrue(capture.accept("chrome.example", generation: capture.generation))
        preferences.enabledBrowsers.remove(chrome.bundleID)
        capture.update(foreground: chrome, preferences: preferences, active: true)
        XCTAssertNil(capture.domain)
        XCTAssertNil(capture.browser)
    }

    func testPauseAndIdleDiscardCachedDomainsAndLateResultsEvenAfterResume() {
        var capture = BrowserCapture()
        var preferences = Preferences()
        preferences.enabledBrowsers.insert(safari.bundleID)
        preferences.trackingEnabled = true
        capture.update(foreground: safari, preferences: preferences, active: true)
        for pause in [true, false] {
            let pending = capture.generation
            XCTAssertTrue(capture.accept("first.example", generation: pending))
            preferences.trackingEnabled = !pause
            capture.update(foreground: safari, preferences: preferences, active: pause)
            XCTAssertNil(capture.browser)
            XCTAssertNil(capture.domain)
            preferences.trackingEnabled = true
            capture.update(foreground: safari, preferences: preferences, active: true)
            XCTAssertEqual(capture.browser, .safari)
            XCTAssertFalse(capture.accept("stale.example", generation: pending))
            XCTAssertNil(capture.domain)
        }
    }
}

extension BrowserCaptureTests {
    func testSiteBlockingDoesNotGrantTrackingAndRejectsStaleChecks() throws {
        var timer = PomodoroEngine()
        timer.start(kind: .focus, configuration: TimerConfiguration(), at: Date(timeIntervalSince1970: 100), monotonic: 0)
        var p = Preferences()
        p.sites.enabled = true
        p.sites.add("youtube.com")
        p.sites.browsers.insert(safari.bundleID)
        func check(_ front: String?, _ generation: Int = 1) -> SiteCheck? {
            SiteCheck(front: front, preferences: p, timer: timer, generation: generation)
        }
        let pending = try XCTUnwrap(check(safari.bundleID))
        XCTAssertNil(check(SupportedBrowser.chrome.rawValue))
        XCTAssertNil(check(nil))
        XCTAssertNotEqual(pending, check(safari.bundleID, 2))
        var capture = BrowserCapture()
        capture.update(foreground: safari, preferences: p, active: true)
        XCTAssertNil(capture.browser)
        XCTAssertFalse(capture.accept("youtube.com", generation: capture.generation))
        XCTAssertNil(capture.domain)
        p.blocking = BlockList(enabled: true, apps: [BlockedApp(id: safari.bundleID, name: "Safari")])
        XCTAssertNil(check(safari.bundleID))
        p.blocking.enabled = false
        p.rules = [TrackingRule(kind: .app, value: safari.bundleID, category: .work, excluded: true)]
        XCTAssertNil(check(safari.bundleID))
    }

    func testWebsiteSettingsSurviveReviewAndOldTrackingDoesNotGrantConsent() throws {
        var p = try JSONDecoder().decode(Preferences.self, from: Data(#"{"trackingEnabled":true,"enabledBrowsers":["com.apple.Safari"]}"#.utf8))
        XCTAssertEqual(p.sites, SiteBlockList())
        p.sites.enabled = true
        p.sites.add("https://news.example.com/home")
        p.sites.browsers.insert(SupportedBrowser.chrome.rawValue)
        p.completeSetup(FocusRhythm())
        let copy = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(copy.sites, p.sites)
        XCTAssertEqual(copy.enabledBrowsers, [safari.bundleID])
        XCTAssertFalse(copy.trackingEnabled)
    }

    func testOpeningNewTabNeverNavigatesOrClosesTheOriginal() {
        for browser in SupportedBrowser.allCases {
            let script = browser.newTabScript
            XCTAssertTrue(script.contains("timeout of 1 second"))
            XCTAssertTrue(script.contains("make new tab"))
            XCTAssertFalse(script.contains("URL"))
            XCTAssertFalse(script.contains("close"))
        }
    }
}
