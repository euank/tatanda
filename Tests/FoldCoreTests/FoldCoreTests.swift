import XCTest
@testable import FoldCore

final class FoldCoreTests: XCTestCase {
    private func temporaryURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("events.bin")
    }
    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    func testEveryAppendAddsExactlySixteenBytesAndPreservesPrefix() throws {
        let url = try temporaryURL()
        let log = try EventLog(url: url)
        for i in 0..<2000 {
            try log.append(FoldEvent(state: i.isMultiple(of: 2) ? .closed : .open,
                                     date: Date(timeIntervalSince1970: Double(i))))
        }
        let before = try Data(contentsOf: url)
        XCTAssertEqual(before.count, 2000 * 16)
        try log.append(FoldEvent(state: .closed, date: Date(timeIntervalSince1970: 2000)))
        let after = try Data(contentsOf: url)
        XCTAssertEqual(after.count - before.count, 16)
        XCTAssertEqual(after.prefix(before.count), before)
        var count = 0
        try log.scan { _ in count += 1 }
        XCTAssertEqual(count, 2001)
    }

    func testReopenRoundTripAndAppendAfterScan() throws {
        let url = try temporaryURL()
        let events = [FoldEvent(state: .open, date: date("2026-11-30T01:02:03Z")),
                      FoldEvent(state: .closed, date: date("2026-11-30T01:02:04Z"))]
        for event in events { try EventLog(url: url).append(event) }
        let reopened = try EventLog(url: url)
        var read: [FoldEvent] = []
        try reopened.scan { read.append($0) }
        XCTAssertEqual(read, events)
        try reopened.append(events[0])
        read = []
        try reopened.scan { read.append($0) }
        XCTAssertEqual(read, events + [events[0]])
    }

    func testRecoversPartialTailWithoutLosingValidEvents() throws {
        let url = try temporaryURL()
        let event = FoldEvent(state: .closed, date: Date(timeIntervalSince1970: 123))
        try EventLog(url: url).append(event)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data([1, 2, 3]))
        try handle.close()
        let log = try EventLog(url: url)
        XCTAssertEqual(log.recoveredBytes, 3)
        var read: [FoldEvent] = []
        try log.scan { read.append($0) }
        XCTAssertEqual(read, [event])
        try log.append(event)
        XCTAssertEqual(try Data(contentsOf: url).count, 32)
    }

    func testCorruptionFailsWithoutRewritingHistory() throws {
        let url = try temporaryURL()
        try EventLog(url: url).append(FoldEvent(state: .open, date: Date()))
        var data = try Data(contentsOf: url)
        data[5] ^= 0xff
        try data.write(to: url)
        let log = try EventLog(url: url)
        XCTAssertThrowsError(try log.scan { _ in })
        XCTAssertEqual(try Data(contentsOf: url), data)
    }

    func testInvalidTimestampDoesNotAppend() throws {
        let url = try temporaryURL()
        let log = try EventLog(url: url)
        XCTAssertThrowsError(try log.append(FoldEvent(state: .closed, date: Date(timeIntervalSince1970: .nan))))
        XCTAssertEqual(try Data(contentsOf: url).count, 0)
    }

    func testCalendarTotalsAndEmptyBuckets() {
        var stats = Statistics(calendar: utcCalendar())
        stats.add(FoldEvent(state: .closed, date: date("2026-10-31T23:59:59Z")))
        stats.add(FoldEvent(state: .closed, date: date("2026-11-01T00:00:00Z")))
        stats.add(FoldEvent(state: .closed, date: date("2026-11-02T12:00:00Z")))
        stats.add(FoldEvent(state: .open, date: date("2026-11-02T12:01:00Z")))
        XCTAssertEqual(stats.lifetime, 3)
        XCTAssertEqual(stats.opens, 1)
        XCTAssertEqual(stats.today(at: date("2026-11-02T22:00:00Z")), 1)
        XCTAssertEqual(stats.buckets(period: .day, endingAt: date("2026-11-03T12:00:00Z"), count: 4).map(\.count), [1, 1, 1, 0])
        XCTAssertEqual(stats.buckets(period: .week, endingAt: date("2026-11-03T12:00:00Z"), count: 2).map(\.count), [2, 1])
        XCTAssertEqual(stats.buckets(period: .month, endingAt: date("2026-11-03T12:00:00Z"), count: 2).map(\.count), [1, 2])
    }

    func testDSTAndTimezoneCalendarDays() {
        var calendar = utcCalendar()
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        var stats = Statistics(calendar: calendar)
        for timestamp in ["2026-11-01T05:30:00Z", "2026-11-01T06:30:00Z"] {
            stats.add(FoldEvent(state: .closed, date: date(timestamp)))
        }
        XCTAssertEqual(stats.today(at: date("2026-11-01T23:00:00Z")), 2)
        XCTAssertEqual(stats.buckets(period: .day, endingAt: date("2026-11-02T12:00:00Z"), count: 3).map(\.count), [0, 2, 0])
    }

    func testAverageIncludesEmptyDaysAndExcludesTodayAndFuture() throws {
        var stats = Statistics(calendar: utcCalendar())
        // Recording order need not be chronological. An opening starts history too.
        stats.add(FoldEvent(state: .closed, date: date("2026-11-03T12:00:00Z")))
        stats.add(FoldEvent(state: .closed, date: date("2026-11-03T13:00:00Z")))
        stats.add(FoldEvent(state: .open, date: date("2026-11-01T23:00:00Z")))
        stats.add(FoldEvent(state: .closed, date: date("2026-11-04T00:00:00Z")))
        stats.add(FoldEvent(state: .closed, date: date("2026-11-05T12:00:00Z")))
        let average = try XCTUnwrap(stats.averageFoldsPerDay(at: date("2026-11-04T12:00:00Z")))
        XCTAssertEqual(average, 2.0 / 3.0, accuracy: 0.000001)
    }

    func testAverageRequiresPastHistoryAndAllowsZeroFolds() {
        let now = date("2026-11-04T12:00:00Z")
        var stats = Statistics(calendar: utcCalendar())
        XCTAssertNil(stats.averageFoldsPerDay(at: now))
        stats.add(FoldEvent(state: .closed, date: date("2026-11-05T12:00:00Z")))
        XCTAssertNil(stats.averageFoldsPerDay(at: now))
        stats.add(FoldEvent(state: .closed, date: date("2026-11-04T01:00:00Z")))
        XCTAssertNil(stats.averageFoldsPerDay(at: now))
        stats.add(FoldEvent(state: .open, date: date("2026-11-03T23:00:00Z")))
        XCTAssertEqual(stats.averageFoldsPerDay(at: now), 0)
    }

    func testAverageUsesLocalCalendarDaysAcrossDST() {
        var calendar = utcCalendar()
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        // These two-day intervals contain 47 and 49 hours respectively.
        for (first, second, today) in [
            ("2026-03-07T12:00:00Z", "2026-03-08T12:00:00Z", "2026-03-09T04:00:00Z"),
            ("2026-10-31T12:00:00Z", "2026-11-01T12:00:00Z", "2026-11-02T05:00:00Z"),
        ] {
            var stats = Statistics(calendar: calendar)
            stats.add(FoldEvent(state: .closed, date: date(first)))
            stats.add(FoldEvent(state: .closed, date: date(second)))
            stats.add(FoldEvent(state: .closed, date: date(today)))
            XCTAssertEqual(stats.averageFoldsPerDay(at: date(today)), 1)
        }
    }

    func testConcurrentIntentRunsAndRepeatedClosesAreAllRecorded() async throws {
        let url = try temporaryURL()
        let store = FoldStore(url: url)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<100 { group.addTask { try await store.record(.closed) } }
            try await group.waitForAll()
        }
        let stats = try await store.statistics()
        XCTAssertEqual(stats.lifetime, 100)
        XCTAssertEqual(stats.recent.count, 20)
        XCTAssertEqual(try Data(contentsOf: url).count, 1600)
    }

    func testCSVExportsAllEventsAndPreservesHistory() async throws {
        let url = try temporaryURL()
        let store = FoldStore(url: url)
        // Beyond the recent-event limit, with duplicates and fractional timestamps.
        let events = (0..<45).map { index in
            FoldEvent(state: index.isMultiple(of: 3) ? .open : .closed,
                      date: Date(timeIntervalSince1970: 1_790_000_000.123456 + Double(index / 2)))
        }
        for event in events { try await store.record(event.state, at: event.date) }
        let before = try Data(contentsOf: url)
        let exported = try await store.exportCSV()
        defer { try? FileManager.default.removeItem(at: exported) }
        let rows = try String(contentsOf: exported, encoding: .utf8).components(separatedBy: "\r\n")
        XCTAssertEqual(rows.first, "state,timestamp_unix_seconds")
        XCTAssertEqual(rows.last, "")
        XCTAssertEqual(rows.count, events.count + 2)
        for (row, event) in zip(rows.dropFirst(), events) {
            let fields = row.split(separator: ",")
            XCTAssertEqual(fields.count, 2)
            XCTAssertEqual(String(fields[0]), event.state == .closed ? "closed" : "open")
            XCTAssertEqual(try XCTUnwrap(Double(fields[1])), event.date.timeIntervalSince1970)
        }
        XCTAssertEqual(try Data(contentsOf: url), before)
        try await store.record(.closed)
        let stats = try await store.statistics()
        XCTAssertEqual(stats.lifetime + stats.opens, events.count + 1)
    }

    func testCSVEmptyHistoryHasHeader() async throws {
        let store = FoldStore(url: try temporaryURL())
        let exported = try await store.exportCSV()
        defer { try? FileManager.default.removeItem(at: exported) }
        XCTAssertEqual(try String(contentsOf: exported, encoding: .utf8),
                       "state,timestamp_unix_seconds\r\n")
    }

    func testCSVRejectsCorruptHistoryWithoutChangingIt() async throws {
        let url = try temporaryURL()
        let store = FoldStore(url: url)
        try await store.record(.open)
        var data = try Data(contentsOf: url)
        data[5] ^= 0xff
        try data.write(to: url)
        do {
            let exported = try await store.exportCSV()
            try? FileManager.default.removeItem(at: exported)
            XCTFail("Corrupt history must not produce a successful export")
        } catch EventLog.LogError.corruptRecord {
            // Expected: never offer a partial export as complete history.
        }
        XCTAssertEqual(try Data(contentsOf: url), data)
    }
}
