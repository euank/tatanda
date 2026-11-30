import Foundation

public enum FoldState: UInt8, Sendable { case closed = 0, open = 1 }
public struct FoldEvent: Equatable, Sendable {
    public let state: FoldState
    public let date: Date
    public init(state: FoldState, date: Date) { self.state = state; self.date = date }
}

