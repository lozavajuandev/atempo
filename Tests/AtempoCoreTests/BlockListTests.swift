import XCTest
@testable import AtempoCore

final class BlockListTests: XCTestCase {
    private let chat = BlockedApp(id: "com.example.Chat", name: "Chat")
    private let video = BlockedApp(id: "com.example.Video", name: "Video")
    private let start = Date(timeIntervalSince1970: 1_730_000_000)

    private func running(_ kind: SessionKind = .focus) -> PomodoroEngine {
        var timer = PomodoroEngine()
        timer.start(kind: kind, configuration: TimerConfiguration(), at: start, monotonic: 0)
        return timer
    }

    func testAppsPauseOnlyWhileFocusRuns() {
        var list = BlockList(enabled: true, apps: [chat])
        var timer = running()
        XCTAssertTrue(list.active(during: timer))
        timer.pause(at: start, monotonic: 60)
        XCTAssertFalse(list.active(during: timer))
        timer.resume(at: start, monotonic: 90)
        XCTAssertTrue(list.active(during: timer))
        _ = timer.end(at: start, monotonic: 120)
        XCTAssertFalse(list.active(during: timer))
        XCTAssertFalse(list.active(during: running(.shortBreak)))
        list.enabled = false
        XCTAssertFalse(list.active(during: running()))
        XCTAssertFalse(BlockList(enabled: true).active(during: running()))
    }

    func testListIgnoresCaseAndTogglesOnce() {
        var list = BlockList(enabled: true)
        list.toggle(chat)
        XCTAssertEqual(list.app("COM.EXAMPLE.chat"), chat)
        list.toggle(BlockedApp(id: "com.example.chat", name: "Other name"))
        XCTAssertTrue(list.apps.isEmpty)
    }

    func testHidingTheAppKeepsThePauseUntilThePersonMovesOn() {
        let list = BlockList(enabled: true, apps: [chat, video])
        let timer = running()
        var gate = PauseGate()
        XCTAssertEqual(gate.front("com.example.Editor", in: list, during: timer, at: 10), .none)
        XCTAssertEqual(gate.front(chat.id, in: list, during: timer, at: 11), .cover(chat))
        // The system brings the editor forward as soon as the chat is hidden.
        XCTAssertEqual(gate.front("com.example.Editor", in: list, during: timer, at: 11.3), .hold)
        // A slow launch asks for the front again, and another paused app can take its turn.
        XCTAssertEqual(gate.front(chat.id, in: list, during: timer, at: 14), .cover(chat))
        XCTAssertEqual(gate.front(video.id, in: list, during: timer, at: 14.5), .cover(video))
        XCTAssertEqual(gate.front("com.example.Editor", in: list, during: timer, at: 15), .hold)
        XCTAssertEqual(gate.front("com.example.Mail", in: list, during: timer, at: 20), .uncover)
        XCTAssertNil(gate.app)
        XCTAssertEqual(gate.front("com.example.Mail", in: list, during: timer, at: 21), .none)
    }

    func testPausingTheSessionReleasesTheApp() {
        let list = BlockList(enabled: true, apps: [chat])
        var timer = running()
        var gate = PauseGate()
        XCTAssertEqual(gate.front(chat.id, in: list, during: timer, at: 1), .cover(chat))
        timer.pause(at: start, monotonic: 2)
        XCTAssertEqual(gate.front(chat.id, in: list, during: timer, at: 2), .uncover)
        XCTAssertEqual(gate.front(chat.id, in: list, during: timer, at: 3), .none)
        timer.resume(at: start, monotonic: 4)
        XCTAssertEqual(gate.front(chat.id, in: list, during: timer, at: 4), .cover(chat))
        XCTAssertEqual(gate.end(), .uncover)
        XCTAssertEqual(gate.end(), .none)
    }
}
