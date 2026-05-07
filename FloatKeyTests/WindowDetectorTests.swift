import XCTest
import ApplicationServices
@testable import FloatKey

final class WindowDetectorTests: XCTestCase {

    private func mock(width: Double, height: Double, subrole: String?) -> CandidateWindow {
        CandidateWindow(
            element: AXUIElementCreateSystemWide(),
            size: CGSize(width: width, height: height),
            subrole: subrole
        )
    }

    func testStandardLargeWindowFails() {
        let c = mock(width: 800, height: 600, subrole: kAXStandardWindowSubrole as String)
        XCTAssertFalse(CandidateWindow.passesFilter(c))
    }

    func testStandardSmallWindowPasses() {
        let c = mock(width: 300, height: 200, subrole: kAXStandardWindowSubrole as String)
        XCTAssertTrue(CandidateWindow.passesFilter(c))
    }

    func testNonStandardLargeWindowPasses() {
        let c = mock(width: 800, height: 600, subrole: "AXFloatingWindow")
        XCTAssertTrue(CandidateWindow.passesFilter(c))
    }

    func testNonStandardSmallWindowPasses() {
        let c = mock(width: 300, height: 200, subrole: "AXFloatingWindow")
        XCTAssertTrue(CandidateWindow.passesFilter(c))
    }

    func testNilSubroleAlwaysCountsAsNotStandard() {
        let big = mock(width: 1200, height: 900, subrole: nil)
        let small = mock(width: 200, height: 150, subrole: nil)
        XCTAssertTrue(CandidateWindow.passesFilter(big))
        XCTAssertTrue(CandidateWindow.passesFilter(small))
    }

    // Spec defines the size cutoff as strictly less-than (width < 500,
    // height < 400). The boundary cases below pin the contract.
    func testWidth499IsSmall() {
        let c = mock(width: 499, height: 200, subrole: kAXStandardWindowSubrole as String)
        XCTAssertTrue(CandidateWindow.passesFilter(c))
    }

    func testWidth500IsNotSmall() {
        let c = mock(width: 500, height: 200, subrole: kAXStandardWindowSubrole as String)
        XCTAssertFalse(CandidateWindow.passesFilter(c))
    }

    func testHeight399IsSmall() {
        let c = mock(width: 100, height: 399, subrole: kAXStandardWindowSubrole as String)
        XCTAssertTrue(CandidateWindow.passesFilter(c))
    }

    func testHeight400IsNotSmall() {
        let c = mock(width: 100, height: 400, subrole: kAXStandardWindowSubrole as String)
        XCTAssertFalse(CandidateWindow.passesFilter(c))
    }

    func testSmallestByAreaSelectsMinArea() {
        let big = mock(width: 400, height: 300, subrole: nil)
        let medium = mock(width: 300, height: 200, subrole: nil)
        let small = mock(width: 200, height: 100, subrole: nil)
        let pick = CandidateWindow.smallestByArea([big, medium, small])
        XCTAssertEqual(pick?.size.width, 200)
        XCTAssertEqual(pick?.size.height, 100)
    }

    func testSmallestByAreaSkipsFilterFailures() {
        let large = mock(width: 1200, height: 800, subrole: kAXStandardWindowSubrole as String)
        let small = mock(width: 320, height: 180, subrole: kAXStandardWindowSubrole as String)
        let pick = CandidateWindow.smallestByArea([large, small])
        XCTAssertEqual(pick?.size.width, 320)
    }

    func testEmptyReturnsNil() {
        XCTAssertNil(CandidateWindow.smallestByArea([]))
    }

    func testAllFilteredOutReturnsNil() {
        let a = mock(width: 1200, height: 800, subrole: kAXStandardWindowSubrole as String)
        let b = mock(width: 1000, height: 700, subrole: kAXStandardWindowSubrole as String)
        XCTAssertNil(CandidateWindow.smallestByArea([a, b]))
    }
}
