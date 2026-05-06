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

    func testEnterMoveFromMoveIsIdempotent() {
        let state = AppState()
        state.enterDetect()
        state.enterMove()
        state.enterMove()
        XCTAssertEqual(state.mode, .move)
    }

    func testEnterResizeFromIdleIsNoOp() {
        let state = AppState()
        state.enterResize()
        XCTAssertEqual(state.mode, .idle)
    }

    func testEnterResizeFromDetectStartsAtEdges() {
        let state = AppState()
        state.enterDetect()
        state.enterResize()
        XCTAssertEqual(state.mode, .resize(.edges))
    }

    func testEnterResizeFromMoveSkipsIdle() {
        let state = AppState()
        state.enterDetect()
        state.enterMove()
        state.enterResize()
        XCTAssertEqual(state.mode, .resize(.edges))
    }

    func testEnterResizeFromResizePreservesSubmode() {
        let state = AppState()
        state.enterDetect()
        state.enterResize()
        state.toggleResizeSubmode()
        XCTAssertEqual(state.mode, .resize(.scale))
        state.enterResize()
        XCTAssertEqual(state.mode, .resize(.scale), "second S press must not reset submode to .edges")
    }

    func testToggleResizeSubmodeEdgesToScale() {
        let state = AppState()
        state.enterDetect()
        state.enterResize()
        state.toggleResizeSubmode()
        XCTAssertEqual(state.mode, .resize(.scale))
    }

    func testToggleResizeSubmodeScaleToEdges() {
        let state = AppState()
        state.enterDetect()
        state.enterResize()
        state.toggleResizeSubmode()
        state.toggleResizeSubmode()
        XCTAssertEqual(state.mode, .resize(.edges))
    }

    func testToggleResizeSubmodeFromIdleIsNoOp() {
        let state = AppState()
        state.toggleResizeSubmode()
        XCTAssertEqual(state.mode, .idle)
    }

    func testToggleResizeSubmodeFromMoveIsNoOp() {
        let state = AppState()
        state.enterDetect()
        state.enterMove()
        state.toggleResizeSubmode()
        XCTAssertEqual(state.mode, .move)
    }

    func testExitToIdleFromDetect() {
        let state = AppState()
        state.enterDetect()
        state.exitToIdle()
        XCTAssertEqual(state.mode, .idle)
    }

    func testExitToIdleFromMove() {
        let state = AppState()
        state.enterDetect()
        state.enterMove()
        state.exitToIdle()
        XCTAssertEqual(state.mode, .idle)
    }

    func testExitToIdleFromResize() {
        let state = AppState()
        state.enterDetect()
        state.enterResize()
        state.exitToIdle()
        XCTAssertEqual(state.mode, .idle)
    }

    func testExitToIdleFromIdleIsIdempotent() {
        let state = AppState()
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
