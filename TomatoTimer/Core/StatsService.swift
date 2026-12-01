import Foundation
import SwiftData

enum StatsPeriod {
    case today, week, month
}

enum DailyStatsRange: Int {
    case last7 = 7
    case last30 = 30
}

struct FocusTotals: Equatable {
    fileprivate(set) var duration: TimeInterval = 0
    fileprivate(set) var count = 0

    fileprivate mutating func add(_ session: FocusSession) {
        duration += session.duration
        count += 1
    }
}

struct DailyFocusTotals: Identifiable {
    let day: Date
    let totals: FocusTotals

    var id: Date { day }
}

@MainActor
final class StatsService {
    private var modelContext: ModelContext?
    private let calendar: Calendar

    init(container: ModelContainer? = nil, calendar: Calendar = .autoupdatingCurrent) {
        modelContext = container.map { ModelContext($0) }
        self.calendar = calendar
    }

    func record(_ session: FocusSession) throws {
        let context = try context()
        context.insert(session)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    func summary(for period: StatsPeriod, asOf date: Date = .now) throws -> FocusTotals {
        let component: Calendar.Component
        switch period {
        case .today: component = .day
        case .week: component = .weekOfYear
        case .month: component = .month
        }
        guard let interval = calendar.dateInterval(of: component, for: date) else {
            return FocusTotals()
        }
        let sessions = try context().fetch(descriptor(in: interval, asOf: date))
        return sessions.reduce(into: FocusTotals()) { $0.add($1) }
    }

    func dailyTotals(for range: DailyStatsRange, asOf date: Date = .now) throws -> [DailyFocusTotals] {
        guard let today = calendar.dateInterval(of: .day, for: date) else { return [] }
        let days = (0..<range.rawValue).reversed().compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today.start).map(calendar.startOfDay(for:))
        }
        guard let firstDay = days.first else { return [] }
        let interval = DateInterval(start: firstDay, end: today.end)
        let sessions = try context().fetch(descriptor(in: interval, asOf: date))
        var totalsByDay: [Date: FocusTotals] = [:]
        for session in sessions {
            totalsByDay[calendar.startOfDay(for: session.end), default: FocusTotals()].add(session)
        }
        return days.map { DailyFocusTotals(day: $0, totals: totalsByDay[$0] ?? FocusTotals()) }
    }

    /// An unfinished today keeps yesterday's streak active until the day ends.
    func streak(asOf date: Date = .now) throws -> Int {
        guard var day = calendar.dateInterval(of: .day, for: date) else { return 0 }
        let context = try context()
        if try !hasSession(on: day, asOf: date, in: context) {
            guard let yesterday = dayBefore(day) else { return 0 }
            day = yesterday
        }
        var count = 0
        while try hasSession(on: day, asOf: date, in: context) {
            count += 1
            guard let previous = dayBefore(day) else { break }
            day = previous
        }
        return count
    }

    private func dayBefore(_ day: DateInterval) -> DateInterval? {
        guard let previous = calendar.date(byAdding: .day, value: -1, to: day.start) else { return nil }
        return calendar.dateInterval(of: .day, for: previous)
    }

    private func hasSession(on day: DateInterval, asOf date: Date, in context: ModelContext) throws -> Bool {
        var fetch = descriptor(in: day, asOf: date)
        fetch.fetchLimit = 1
        return try context.fetchCount(fetch) > 0
    }

    private func descriptor(in interval: DateInterval, asOf date: Date) -> FetchDescriptor<FocusSession> {
        let start = interval.start
        let end = interval.end
        return FetchDescriptor(predicate: #Predicate { session in
            session.end >= start && session.end < end && session.end <= date
        })
    }

    private func context() throws -> ModelContext {
        if let modelContext { return modelContext }
        let container = try ModelContainer(
            for: FocusSession.self,
            configurations: ModelConfiguration(cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        modelContext = context
        return context
    }
}
