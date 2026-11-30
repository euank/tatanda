import Foundation

/// App and App Intents share this actor in the app process (no intent extension).
/// Construction is cheap. Only an explicit dashboard request scans history.
public actor FoldStore {
    private let url: URL
    public init(url: URL) { self.url = url }
    public func record(_ state: FoldState, at date: Date = Date()) throws {
        let log = try EventLog(url: url)
        try log.append(FoldEvent(state: state, date: date))
    }
    public func statistics(calendar: Calendar = .current) throws -> Statistics {
        let log = try EventLog(url: url)
        var result = Statistics(calendar: calendar)
        try log.scan { result.add($0) }
        return result
    }
}
