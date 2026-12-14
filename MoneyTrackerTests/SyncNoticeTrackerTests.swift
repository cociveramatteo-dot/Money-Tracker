import XCTest
@testable import MoneyTracker

@MainActor
final class SyncNoticeTrackerTests: XCTestCase {
    func testNormalSyncStaysSilent() {
        var tracker = SyncNoticeTracker()
        for status: SyncStatus in [.idle, .syncing, .idle] {
            XCTAssertNil(tracker.notice(for: status))
        }
    }

    func testOfflineIsSaidOnceThenBackOnline() {
        var tracker = SyncNoticeTracker()
        XCTAssertEqual(tracker.notice(for: .offline), .offline)
        XCTAssertNil(tracker.notice(for: .syncing))
        XCTAssertNil(tracker.notice(for: .waitingForRetry(attempt: 1)))
        XCTAssertNil(tracker.notice(for: .offline))
        XCTAssertEqual(tracker.notice(for: .idle), .backOnline)
        XCTAssertNil(tracker.notice(for: .idle))
    }

    func testFailureIsSaidOnceThenRecovered() {
        var tracker = SyncNoticeTracker()
        XCTAssertEqual(tracker.notice(for: .waitingForRetry(attempt: 1)), .failed)
        XCTAssertNil(tracker.notice(for: .syncing))
        XCTAssertNil(tracker.notice(for: .waitingForRetry(attempt: 2)))
        XCTAssertEqual(tracker.notice(for: .idle), .recovered)
    }
}
