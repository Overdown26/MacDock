import XCTest
@testable import MacDock

final class CommandTabTests: XCTestCase {
    private func run(_ keys: [Int64]) -> Bool {
        var sequence = CommandTabRestorer.Sequence()
        keys.forEach { sequence.keyDown($0, command: true) }
        return sequence.flagsChanged(command: false)
    }

    func testReleasingCommandAfterTabSwitches() {
        XCTAssertTrue(run([48]))
        XCTAssertTrue(run([48, 48, 48]))
    }

    func testOtherShortcutsAndCancellingDoNot() {
        XCTAssertFalse(run([8]))       // Command+C
        XCTAssertFalse(run([48, 53]))  // cancelled with Escape
        XCTAssertFalse(run([48, 12]))  // quit from the switcher
        XCTAssertFalse(run([]))
    }

    func testOnlyOnce() {
        var sequence = CommandTabRestorer.Sequence()
        sequence.keyDown(48, command: true)
        XCTAssertFalse(sequence.flagsChanged(command: true)) // Shift pressed meanwhile
        XCTAssertTrue(sequence.flagsChanged(command: false))
        XCTAssertFalse(sequence.flagsChanged(command: false))
    }
}
