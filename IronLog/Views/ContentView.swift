import SwiftUI

enum MainTab: Hashable {
    case session
    case exercises
    case journal
    case data
}

struct ContentView: View {
    @Environment(WorkoutStore.self) private var store
    @State private var selectedTab: MainTab = .session

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                SessionTabView()
                    .tabItem {
                        Label("Session", systemImage: "square.and.pencil")
                    }
                    .tag(MainTab.session)

                ExercisesHomeView()
                    .tabItem {
                        Label("Exercises", systemImage: "chart.xyaxis.line")
                    }
                    .tag(MainTab.exercises)

                JournalTabView()
                    .tabItem {
                        Label("Journal", systemImage: "book.closed")
                    }
                    .tag(MainTab.journal)

                SettingsTabView()
                    .tabItem {
                        Label("Data", systemImage: "slider.horizontal.3")
                    }
                    .tag(MainTab.data)
            }
            .tint(Theme.ink)

            if store.restSecondsRemaining > 0 {
                MinimalRestBar()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 56)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(store.appearance.colorScheme)
        .animation(.easeOut(duration: 0.2), value: store.restSecondsRemaining > 0)
    }
}

struct MinimalRestBar: View {
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        HStack(spacing: 12) {
            Text("REST")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .kerning(1.0)
                .opacity(0.7)

            Text(formatSeconds(store.restSecondsRemaining))
                .font(.system(size: 14, weight: .bold, design: .monospaced))

            Spacer()

            Button("+15s") {
                store.startRestTimer(seconds: store.restSecondsRemaining + 15)
            }
            .font(.system(size: 12, weight: .semibold, design: .monospaced))

            Button("Done") {
                store.stopRestTimer()
            }
            .font(.system(size: 12, weight: .semibold))
            .opacity(0.75)
        }
        .foregroundStyle(Theme.inkInverted)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func formatSeconds(_ total: Int) -> String {
        String(format: "%d:%02d", total / 60, total % 60)
    }
}
