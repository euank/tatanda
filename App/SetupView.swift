import SwiftUI

struct SetupView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Automatic counting") {
                    Text("Requires iPhone Duo and the Opened or Closed personal automation trigger (reported available in iOS 27.2+). You create these automations in Shortcuts; Tatanda cannot install them for you.")
                }
                Section("1. Record closes") {
                    Text("Open Shortcuts → Automation → +. Find Opened or Closed and choose When iPhone is Closed.")
                    Text("Choose Run Immediately, then add Tatanda’s Record Close action. Save the automation.")
                }
                Section("2. Record opens") {
                    Text("Create a second automation for When iPhone is Opened. Choose Run Immediately, add Tatanda’s Record Open action, and save.")
                }
                Section("3. Check both") {
                    Text("Leave Tatanda, open and close your iPhone, then return. Recent events should show one Opened and one Closed entry with new timestamps. Test once while locked, too.")
                    Text("If the trigger is missing, check your iOS version. Some Shortcuts versions show + → Edit → Search → Automation before you can select Opened or Closed.")
                }
                Section("Keep one automation per direction") {
                    Text("Each action run records exactly one event. Duplicate automations or manually running the action add extra events. There is no live hinge counting or inferred catch-up, so the same fold cannot be counted by two different sources.")
                    Text("The phone must have been unlocked once after a restart before protected history can be written. Failed or disabled automations cannot be reconstructed later.")
                }
            }
            .navigationTitle("Set up counting")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
