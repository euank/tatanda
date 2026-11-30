import Foundation
import FoldCore

// No dashboard/model initialization here: background intent startup stays small.
enum Storage {
    static let store = FoldStore(url: directory.appendingPathComponent("events-v1.bin"))
    private static var directory: URL {
        let url = URL.applicationSupportDirectory.appendingPathComponent("Tatanda", isDirectory: true)
        return url
    }
}
