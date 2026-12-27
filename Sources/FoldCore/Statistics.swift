import Foundation

public enum Period: String, CaseIterable, Sendable { case day = "Day", week = "Week", month = "Month"
    public var component: Calendar.Component {
        switch self { case .day: return .day; case .week: return .weekOfYear; case .month: return .month }
    }
}
public struct Bucket: Identifiable, Sendable {
    public let date: Date
    public let count: Int
    public var id: Date { date }
}
public struct Statistics: Sendable {
    public private(set) var lifetime = 0
    public private(set) var opens = 0
    public private(set) var daily: [Date: Int] = [:]
    public private(set) var recent: [FoldEvent] = []
    private var firstRecordedDay: Date?
    public let calendar: Calendar
    public init(calendar: Calendar = .current) { self.calendar = calendar }
    public mutating func add(_ event: FoldEvent) {
        let day = calendar.startOfDay(for: event.date)
        firstRecordedDay = min(firstRecordedDay ?? day, day)
        if event.state == .closed {
            lifetime += 1
            daily[day, default: 0] += 1
        } else { opens += 1 }
        recent.append(event)
        if recent.count > 20 { recent.removeFirst() }
    }
    public func today(at date: Date) -> Int { daily[calendar.startOfDay(for: date), default: 0] }
    /// Includes zero-fold calendar days from the earliest event through yesterday.
    /// Returns nil until at least one historical day is available.
    public func averageFoldsPerDay(at date: Date) -> Double? {
        let today = calendar.startOfDay(for: date)
        guard let firstRecordedDay,
              let days = calendar.dateComponents([.day], from: firstRecordedDay, to: today).day,
              days > 0 else { return nil }
        let folds = daily.reduce(0) { total, entry in
            total + (entry.key < today ? entry.value : 0)
        }
        return Double(folds) / Double(days)
    }
    public func buckets(period: Period, endingAt end: Date, count: Int = 30) -> [Bucket] {
        guard count > 0, let last = calendar.dateInterval(of: period.component, for: end)?.start else { return [] }
        var totals: [Date: Int] = [:]
        for (day, value) in daily {
            if let start = calendar.dateInterval(of: period.component, for: day)?.start {
                totals[start, default: 0] += value
            }
        }
        return (0..<count).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: period.component, value: -offset, to: last) else { return nil }
            return Bucket(date: date, count: totals[date, default: 0])
        }
    }
}
