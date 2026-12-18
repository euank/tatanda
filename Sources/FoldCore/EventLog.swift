import Foundation

/// Single owner, serial access only. No index, counter file, or historical read on append.
public final class EventLog {
    public static let recordSize = 16
    private let handle: FileHandle
    public private(set) var recoveredBytes: UInt64 = 0
    public enum LogError: Error { case corruptRecord, invalidTimestamp }

    public init(url: URL) throws {
        #if os(iOS)
        let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        #else
        let attributes: [FileAttributeKey: Any] = [:]
        #endif
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: attributes)
        if !FileManager.default.fileExists(atPath: url.path) {
            guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: attributes) else {
                throw CocoaError(.fileWriteUnknown)
            }
        }
        handle = try FileHandle(forUpdating: url)
        let size = try handle.seekToEnd()
        recoveredBytes = size % UInt64(Self.recordSize)
        // A crash can leave a partial final record. Never rewrite valid history.
        if recoveredBytes != 0 { try handle.truncate(atOffset: size - recoveredBytes) }
    }
    deinit { try? handle.close() }

    public func append(_ event: FoldEvent) throws {
        let seconds = event.date.timeIntervalSince1970
        guard seconds.isFinite else { throw LogError.invalidTimestamp }
        var bytes: [UInt8] = [0x54, 0x46, 1, event.state.rawValue]
        let bits = seconds.bitPattern
        for shift in stride(from: 0, to: 64, by: 8) { bytes.append(UInt8(truncatingIfNeeded: bits >> shift)) }
        let checksum = Self.checksum(bytes)
        for shift in stride(from: 0, to: 32, by: 8) { bytes.append(UInt8(truncatingIfNeeded: checksum >> shift)) }
        let end = try handle.seekToEnd()
        do {
            try handle.write(contentsOf: Data(bytes))
            try handle.synchronize()
        } catch {
            // Roll back a failed/partial append before allowing a retry.
            try handle.truncate(atOffset: end)
            throw error
        }
    }

    /// Streaming scan for dashboard refresh or export. Memory does not grow with event count.
    public func scan(_ visit: (FoldEvent) throws -> Void) throws {
        try handle.seek(toOffset: 0)
        while let data = try handle.read(upToCount: 16), !data.isEmpty {
            let b = Array(data)
            guard b.count == 16, b[0] == 0x54, b[1] == 0x46, b[2] == 1,
                  let state = FoldState(rawValue: b[3]) else { throw LogError.corruptRecord }
            let bits = (0..<8).reduce(UInt64(0)) { $0 | UInt64(b[4 + $1]) << ($1 * 8) }
            let checksum = (0..<4).reduce(UInt32(0)) { $0 | UInt32(b[12 + $1]) << ($1 * 8) }
            let seconds = Double(bitPattern: bits)
            guard checksum == Self.checksum(Array(b.prefix(12))), seconds.isFinite else {
                throw LogError.corruptRecord
            }
            try visit(FoldEvent(state: state, date: Date(timeIntervalSince1970: seconds)))
        }
    }
    private static func checksum(_ bytes: [UInt8]) -> UInt32 {
        bytes.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
    }
}
