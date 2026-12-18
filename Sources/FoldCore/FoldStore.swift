import Foundation

/// App and App Intents share this actor in the app process (no intent extension).
/// Construction is cheap. Only explicit dashboard and export requests scan history.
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

    /// Exports every event in recording order. The caller owns the temporary file.
    /// Unix seconds retain the stored Double precision for importing timestamps.
    public func exportCSV() throws -> URL {
        let log = try EventLog(url: url)
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("tatanda-events-v1-\(UUID().uuidString).csv")
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            let output = try FileHandle(forWritingTo: destination)
            defer { try? output.close() }
            try output.write(contentsOf: Data("state,timestamp_unix_seconds\r\n".utf8))
            try log.scan { event in
                let state = event.state == .closed ? "closed" : "open"
                let row = "\(state),\(event.date.timeIntervalSince1970)\r\n"
                try output.write(contentsOf: Data(row.utf8))
            }
            try output.synchronize()
            try output.close()
            return destination
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
}
