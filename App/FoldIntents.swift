import AppIntents
import FoldCore
import Foundation

struct RecordCloseIntent: AppIntent {
    static let title: LocalizedStringResource = "Record Close"
    static let description = IntentDescription("Record one device closure in Tatanda. Use with an automation triggered when the device closes.")
    static var supportedModes: IntentModes { .background }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
    func perform() async throws -> some IntentResult {
        let date = Date()
        try await Storage.store.record(.closed, at: date)
        await MainActor.run {
            NotificationCenter.default.post(name: .foldRecorded, object: nil)
        }
        return .result()
    }
}

struct RecordOpenIntent: AppIntent {
    static let title: LocalizedStringResource = "Record Open"
    static let description = IntentDescription("Record one device opening in Tatanda. Use with an automation triggered when the device opens.")
    static var supportedModes: IntentModes { .background }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
    func perform() async throws -> some IntentResult {
        let date = Date()
        try await Storage.store.record(.open, at: date)
        await MainActor.run {
            NotificationCenter.default.post(name: .foldRecorded, object: nil)
        }
        return .result()
    }
}

struct FoldShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RecordCloseIntent(), phrases: ["Record a close in \(.applicationName)"], shortTitle: "Record Close", systemImageName: "rectangle.compress.vertical")
        AppShortcut(intent: RecordOpenIntent(), phrases: ["Record an open in \(.applicationName)"], shortTitle: "Record Open", systemImageName: "rectangle.expand.vertical")
    }
}

extension Notification.Name {
    static let foldRecorded = Notification.Name("Tatanda.foldRecorded")
}
