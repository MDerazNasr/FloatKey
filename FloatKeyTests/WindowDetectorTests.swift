import XCTest
import ApplicationServices
@testable import FloatKey

final class WindowDetectorTests: XCTestCase {

    private func mock(width: Double, height: Double, subrole: String?, title: String? = nil) -> CandidateWindow {
        CandidateWindow(
            element: AXUIElementCreateSystemWide(),
            size: CGSize(width: width, height: height),
            subrole: subrole,
            title: title
        )
    }

    func testStandardLargePiPTitlePasses() {
        // Helium's 604x340 AXStandardWindow with the "Picture in
        // Picture" title would fail the size and subrole rules; the
        // title-based fallback rescues it.
        let c = mock(width: 604, height: 340, subrole: kAXStandardWindowSubrole as String, title: "Picture in Picture")
        XCTAssertTrue(CandidateWindow.passesFilter(c))
    }

    func testLargeStandardWindowWithoutPiPTitleFails() {
        let c = mock(width: 1200, height: 800, subrole: kAXStandardWindowSubrole as String, title: "Some Webpage - Browser")
        XCTAssertFalse(CandidateWindow.passesFilter(c))
    }

    func testTitleVariants() {
        for title in ["Picture-in-Picture", "Mini Player", "MiniPlayer", "picture in picture"] {
            let c = mock(width: 1200, height: 800, subrole: kAXStandardWindowSubrole as String, title: title)
            XCTAssertTrue(CandidateWindow.passesFilter(c), "expected PiP title '\(title)' to pass")
        }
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

    // Size cutoff: width < 800, height < 600 (bumped from 500x400 to
    // catch larger Chromium PiP windows like Helium's). Boundary cases:
    func testWidth799IsSmall() {
        let c = mock(width: 799, height: 200, subrole: kAXStandardWindowSubrole as String)
        XCTAssertTrue(CandidateWindow.passesFilter(c))
    }

    func testWidth800IsNotSmall() {
        let c = mock(width: 800, height: 200, subrole: kAXStandardWindowSubrole as String)
        XCTAssertFalse(CandidateWindow.passesFilter(c))
    }

    func testHeight599IsSmall() {
        let c = mock(width: 100, height: 599, subrole: kAXStandardWindowSubrole as String)
        XCTAssertTrue(CandidateWindow.passesFilter(c))
    }

    func testHeight600IsNotSmall() {
        let c = mock(width: 100, height: 600, subrole: kAXStandardWindowSubrole as String)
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
