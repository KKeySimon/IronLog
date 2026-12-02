import SwiftUI

@main
struct IronLogApp: App {
    @State private var store = WorkoutStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
        }
    }
}
