import XCTest
@testable import AtempoCore

final class BreathGuideTests: XCTestCase {
    func testWelcomeSettlesThenBreathesTwice() {
        let guide = BreathGuide.welcome
        XCTAssertEqual(guide.duration, 23.5)
        XCTAssertEqual(guide.phase(at: 0), .settle)
        XCTAssertEqual(guide.phase(at: 3.5), .inhale)
        XCTAssertEqual(guide.phase(at: 7.5), .exhale)
        XCTAssertEqual(guide.phase(at: 13.5), .inhale)
        XCTAssertEqual(guide.phase(at: 23.4), .exhale)
        XCTAssertEqual(guide.phase(at: 23.5), .done)
    }

    func testFullnessRisesFallsAndNeverJumps() {
        for guide in [BreathGuide.welcome, .session] {
            let samples = stride(from: 0, through: guide.duration + 1, by: 0.05).map(guide.fullness)
            XCTAssertTrue(samples.allSatisfy { (0...1).contains($0) })
            XCTAssertLessThan(zip(samples, samples.dropFirst()).map { abs($0 - $1) }.max()!, 0.05)
            XCTAssertEqual(guide.fullness(at: guide.settle + guide.inhale), 1, accuracy: 0.001)
            XCTAssertEqual(samples.first, 0)
            XCTAssertEqual(samples.last, 0)
        }
    }
}
