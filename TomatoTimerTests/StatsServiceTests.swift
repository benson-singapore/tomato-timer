import SwiftData
import XCTest
@testable import TomatoTimer

final class StatsServiceTests: XCTestCase {
    @MainActor
    func testCalendarSummariesAndDailyBucketsUseCompletionDates() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let stats = try makeStats(calendar: calendar)
        let now = date("2026-03-11T16:00:00Z")

        try record(1_200, ending: "2026-03-11T04:00:00Z", in: stats)
        try record(1_500, ending: "2026-03-11T14:00:00Z", in: stats)
        try record(1_200, ending: "2026-03-10T13:00:00Z", in: stats)
        try record(1_500, ending: "2026-03-08T13:00:00Z", in: stats)
        try record(1_500, ending: "2026-02-28T22:00:00Z", in: stats)
        try record(1_800, ending: "2026-03-11T18:00:00Z", in: stats)

        XCTAssertEqual(try stats.summary(for: .today, asOf: now).count, 2)
        XCTAssertEqual(try stats.summary(for: .today, asOf: now).duration, 2_700)
        XCTAssertEqual(try stats.summary(for: .week, asOf: now).count, 3)
        XCTAssertEqual(try stats.summary(for: .week, asOf: now).duration, 3_900)
        XCTAssertEqual(try stats.summary(for: .month, asOf: now).count, 4)
        XCTAssertEqual(try stats.summary(for: .month, asOf: now).duration, 5_400)

        let week = try stats.dailyTotals(for: .last7, asOf: now)
        XCTAssertEqual(week.map(\.totals.count), [0, 0, 0, 1, 0, 1, 2])
        XCTAssertEqual(week.map(\.totals.duration), [0, 0, 0, 1_500, 0, 1_200, 2_700])
        XCTAssertEqual(week[4].day.timeIntervalSince(week[3].day), 23 * 3_600)
        let month = try stats.dailyTotals(for: .last30, asOf: now)
        XCTAssertEqual(month.count, 30)
        XCTAssertEqual(month.map(\.totals.count).reduce(0, +), 5)
        XCTAssertEqual(month.last?.day, calendar.startOfDay(for: now))
    }

    @MainActor
    func testStreakCountsDaysAndCanContinueFromYesterday() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let stats = try makeStats(calendar: calendar)
        let now = date("2026-12-01T12:00:00Z")
        XCTAssertEqual(try stats.streak(asOf: now), 0)

        try record(1_500, ending: "2026-11-27T10:00:00Z", in: stats)
        try record(1_200, ending: "2026-11-29T10:00:00Z", in: stats)
        try record(1_500, ending: "2026-11-30T10:00:00Z", in: stats)
        try record(1_500, ending: "2026-11-30T11:00:00Z", in: stats)
        XCTAssertEqual(try stats.streak(asOf: now), 2)
        try record(900, ending: "2026-12-01T00:00:00Z", in: stats)
        XCTAssertEqual(try stats.streak(asOf: now), 3)
        XCTAssertEqual(try stats.streak(asOf: date("2026-12-03T12:00:00Z")), 0)
    }

    @MainActor
    func testCompletedFocusSurvivesReopeningTheDiskStore() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TomatoTimerTests-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let config = ModelConfiguration(url: directory.appendingPathComponent("Focus.store"), cloudKitDatabase: .none)
        let finish = date("2026-12-01T00:30:00Z")
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        do {
            let container = try ModelContainer(for: FocusSession.self, configurations: config)
            let stats = StatsService(container: container, calendar: calendar)
            let defaults = UserDefaults(suiteName: directory.lastPathComponent)!
            defer { defaults.removePersistentDomain(forName: directory.lastPathComponent) }
            var now = finish.addingTimeInterval(-1_500)
            let timer = TimerEngine(
                settings: Settings(defaults: defaults),
                recordFocus: stats.record,
                now: { now },
                automaticallyRefresh: false
            )
            timer.setTaskTag("测试")
            timer.start()
            now = finish
            timer.refresh()
            XCTAssertNil(timer.lastSaveError)
        }
        let reopened = try ModelContainer(for: FocusSession.self, configurations: config)
        let session = try XCTUnwrap(reopened.mainContext.fetch(FetchDescriptor<FocusSession>()).first)
        XCTAssertEqual(session.end, finish)
        XCTAssertEqual(session.phase, .focus)
        XCTAssertEqual(session.tag, "测试")
        XCTAssertEqual(try StatsService(container: reopened, calendar: calendar).summary(for: .today, asOf: finish).count, 1)
    }

    @MainActor
    func testHistoryFiltersCompletedDaysAndTagsBeforePaging() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let stats = try makeStats(calendar: calendar)
        let now = date("2026-12-01T12:00:00Z")
        let pageSize = FocusHistoryPage.size

        for index in 0...pageSize {
            let end = now.addingTimeInterval(-Double(index + 1) * 70)
            try stats.record(FocusSession(start: end.addingTimeInterval(-60), end: end, duration: 60, tag: "Café 写作"))
        }
        for (end, tag) in [(date("2026-10-01T12:00:00Z"), "Café 写作"), (now, nil), (now.addingTimeInterval(60), "Café 写作")] {
            try stats.record(FocusSession(start: end.addingTimeInterval(-60), end: end, duration: 60, tag: tag))
        }

        let first = try stats.history(range: .today, matching: " cafe ", offset: 0, asOf: now)
        let second = try stats.history(range: .today, matching: " cafe ", offset: pageSize, asOf: now)
        XCTAssertEqual(first.rows.count, pageSize)
        XCTAssertTrue(first.hasMore)
        XCTAssertEqual(second.rows.count, 1)
        XCTAssertFalse(second.hasMore)
        XCTAssertEqual(first.rows.first?.end, now.addingTimeInterval(-70))
        XCTAssertEqual(second.rows.first?.end, now.addingTimeInterval(-Double(pageSize + 1) * 70))
        XCTAssertEqual(try stats.history(range: .all, matching: "写作", offset: pageSize, asOf: now).rows.count, 2)
        XCTAssertNil(try stats.history(range: .today, matching: "", offset: 0, asOf: now).rows.first?.tag)
    }

    @MainActor
    private func makeStats(calendar: Calendar) throws -> StatsService {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: FocusSession.self, configurations: config)
        return StatsService(container: container, calendar: calendar)
    }

    @MainActor
    private func record(_ duration: TimeInterval, ending isoDate: String, in stats: StatsService) throws {
        let end = date(isoDate)
        try stats.record(FocusSession(start: end.addingTimeInterval(-duration), end: end, duration: duration, tag: "测试"))
    }

    private func date(_ isoDate: String) -> Date {
        ISO8601DateFormatter().date(from: isoDate)!
    }
}
