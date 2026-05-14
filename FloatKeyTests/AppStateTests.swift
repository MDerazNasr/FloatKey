import XCTest
@testable import FloatKey

@MainActor
final class AppStateTests: XCTestCase {

    func testInitialStateIsIdle() {
        let state = AppState()
        XCTAssertEqual(state.mode, .idle)
        XCTAssertFalse(state.isActive)
    }

    func testEnterDetectFromIdle() {
        let state = AppState()
        state.enterDetect()
        XCTAssertEqual(state.mode, .detect)
        XCTAssertTrue(state.isActive)
    }

    func testEnterMoveFromIdleIsNoOp() {
        let state = AppState()
        state.enterMove()
        XCTAssertEqual(state.mode, .idle)
    }

    func testEnterMoveFromDetect() {
        let state = AppState()
        state.enterDetect()
        state.enterMove()
        XCTAssertEqual(state.mode, .move)
    }

    func testEnterMoveFromResizeSkipsIdle() {
        let state = AppState()
        state.enterDetect()
        state.enterResize()
        state.enterMove()
        XCTAssertEqual(state.mode, .move)
    }

    func testEnterResizeFromIdleIsNoOp() {
        let state = AppState()
        state.enterResize()
        XCTAssertEqual(state.mode, .idle)
    }

    func testEnterResizeFromDetect() {
        let state = AppState()
        state.enterDetect()
        state.enterResize()
        XCTAssertEqual(state.mode, .resize)
    }

    func testEnterResizeFromMoveSkipsIdle() {
        let state = AppState()
        state.enterDetect()
        state.enterMove()
        state.enterResize()
        XCTAssertEqual(state.mode, .resize)
    }

    func testExitToIdleFromAnyMode() {
        let state = AppState()
        state.enterDetect()
        state.exitToIdle()
        XCTAssertEqual(state.mode, .idle)

        state.enterDetect()
        state.enterMove()
        state.exitToIdle()
        XCTAssertEqual(state.mode, .idle)

        state.enterDetect()
        state.enterResize()
        state.exitToIdle()
        XCTAssertEqual(state.mode, .idle)

        state.exitToIdle()
        XCTAssertEqual(state.mode, .idle)
    }

    func testIsActiveTrueInEveryNonIdleMode() {
        let state = AppState()
        state.enterDetect()
        XCTAssertTrue(state.isActive)
        state.enterMove()
        XCTAssertTrue(state.isActive)
        state.enterResize()
        XCTAssertTrue(state.isActive)
        state.exitToIdle()
        XCTAssertFalse(state.isActive)
    }
}
