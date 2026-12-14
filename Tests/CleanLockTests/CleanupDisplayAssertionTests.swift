import IOKit.pwr_mgt
import XCTest
@testable import CleanLockCore

final class CleanupDisplayAssertionTests: XCTestCase {
    func testOnlyIdleDisplaySleepIsPreventedUntilEnd() throws {
        let request = try XCTUnwrap(CleanupDisplayAssertion())
        let id = request.assertionID
        let raw = try XCTUnwrap(IOPMAssertionCopyProperties(id)?.takeRetainedValue())
        let properties = raw as NSDictionary
        XCTAssertEqual(properties[kIOPMAssertionTypeKey] as? String, kIOPMAssertionTypePreventUserIdleDisplaySleep)
        XCTAssertEqual(properties[kIOPMAssertionLevelKey] as? Int, kIOPMAssertionLevelOn)
        request.end()
        XCTAssertNil(IOPMAssertionCopyProperties(id)?.takeRetainedValue())
    }

    func testAbandonedStartReleasesAssertion() throws {
        var request = CleanupDisplayAssertion()
        let id = try XCTUnwrap(request?.assertionID)
        request = nil
        XCTAssertNil(IOPMAssertionCopyProperties(id)?.takeRetainedValue())
    }

    func testWatchdogAndNormalStopCannotReleaseAnotherSession() throws {
        let first = try XCTUnwrap(CleanupDisplayAssertion())
        let second = try XCTUnwrap(CleanupDisplayAssertion())
        defer { second.end() }
        DispatchQueue.concurrentPerform(iterations: 8) { _ in first.end() }
        XCTAssertNil(IOPMAssertionCopyProperties(first.assertionID)?.takeRetainedValue())
        XCTAssertNotNil(IOPMAssertionCopyProperties(second.assertionID)?.takeRetainedValue())
    }
}
