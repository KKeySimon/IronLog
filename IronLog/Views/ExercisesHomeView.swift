import SwiftUI

enum ExerciseGroupFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case today = "Today"
    case chest = "Chest"
    case shoulders = "Shoulders"
    case back = "Back"
    case arms = "Arms"
    case legs = "Legs"
    case core = "Core"
    case cardio = "Cardio"

    var id: String { rawValue }
}

struct ExercisesHomeView: View {
    @Environment(WorkoutStore.self) private var store

    @State private var selectedGroup: ExerciseGroupFilter = .all
    @State private var queryText: String = ""
    @State private var showingNewExercise = false
    @State private var showingReorderSheet = false
    @State private var exercisePendingDelete: ExerciseDefinition?
    @State private var quickLoggedToast: String?

    private var looksLikeQuickLogCommand: Bool {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4 else { return false }
        return trimmed.range(of: #"\s+\d+(\.\d+)?(\s*[x×]\s*\d+(\.\d+)?)?"#, options: .regularExpression) != nil
    }

    private var filteredBaseExercises: [ExerciseDefinition] {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)

        if !trimmed.isEmpty {
            let namePart = trimmed.replacingOccurrences(of: #"\s+[-+]?\d.*$"#, with: "", options: .regularExpression).lowercased()
            let matches = store.exercises.filter {
                $0.name.lowercased().contains(namePart) ||
                $0.category.lowercased().contains(namePart) ||
                $0.equipment.lowercased().contains(namePart)
            }
            return store.sortedExercises(matches)
        }

        let subset: [ExerciseDefinition]
        switch selectedGroup {
        case .all:
            subset = store.exercises
        case .today:
            subset = store.exercises.filter { store.rowSnapshots[$0.name]?.loggedTodayEntry != nil }
        case .chest:
            subset = store.exercises.filter { $0.muscleCategory == .chest }
        case .shoulders:
            subset = store.exercises.filter { $0.muscleCategory == .shoulders }
        case .back:
            subset = store.exercises.filter { $0.muscleCategory == .back }
        case .arms:
            subset = store.exercises.filter { $0.muscleCategory == .biceps || $0.muscleCategory == .triceps }
        case .legs:
            subset = store.exercises.filter { $0.muscleCategory == .legs }
        case .core:
            subset = store.exercises.filter { $0.muscleCategory == .core }
        case .cardio:
            subset = store.exercises.filter { $0.muscleCategory == .cardio }
        }
        return store.sortedExercises(subset)
    }

    /// Groups exercises into sections when "Muscle Group" sort is selected (or shows Pinned section at top)
    private var sectionedExercises: [(header: String?, items: [ExerciseDefinition])] {
        let all = filteredBaseExercises
        guard !all.isEmpty else { return [] }

        let isSearching = !queryText.trimmingCharacters(in: .whitespaces).isEmpty
        if store.sortMode == .muscleGroup && selectedGroup == .all && !isSearching {
            let pinned = all.filter { store.isPinned($0.name) }
            let unpinned = all.filter { !store.isPinned($0.name) }

            var sections: [(header: String?, items: [ExerciseDefinition])] = []
            if !pinned.isEmpty {
                sections.append(("PINNED", pinned))
            }
            for cat in MuscleCategory.allCases {
                let items = unpinned.filter { $0.muscleCategory == cat }
                if !items.isEmpty {
                    sections.append((cat.rawValue.uppercased(), items))
                }
            }
            return sections
        }

        return [(nil, all)]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Editorial Top Header with Sort Menu
                headerBar

                // Dual Search & Notes-Shorthand Bar
                searchOrQuickLogBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)

                // Minimalist Underline Filter Strip
                if queryText.trimmingCharacters(in: .whitespaces).isEmpty {
                    filterStrip
                }

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                // Flat Hairline Exercise Ledger (Plain List with Native Swipe-to-Delete & Pin)
                if sectionedExercises.isEmpty {
                    ScrollView {
                        emptyStateView
                    }
                } else {
                    List {
                        if store.sortMode == .custom && queryText.isEmpty && selectedGroup == .all {
                            HStack {
                                Text("CUSTOM ORDER")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .kerning(0.8)
                                    .foregroundStyle(Theme.muted)
                                Spacer()
                                Button("Drag to Reorder") {
                                    showingReorderSheet = true
                                }
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Theme.ink)
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Theme.subtleFill.opacity(0.5))
                            .listRowSeparatorTint(Theme.border)
                        }

                        ForEach(Array(sectionedExercises.enumerated()), id: \.offset) { _, section in
                            if let header = section.header {
                                HStack {
                                    Text(header)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .kerning(0.8)
                                        .foregroundStyle(Theme.muted)
                                    Spacer()
                                    Text("\(section.items.count)")
                                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                                        .foregroundStyle(Theme.muted)
                                }
                                .padding(.horizontal, 16)
                                .padding(.top, 14)
                                .padding(.bottom, 6)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Theme.canvas)
                                .listRowSeparatorTint(Theme.border)
                            }

                            ForEach(section.items) { ex in
                                let pinned = store.isPinned(ex.name)
                                ZStack {
                                    NavigationLink {
                                        ExerciseLedgerView(exercise: ex)
                                    } label: {
                                        EmptyView()
                                    }
                                    .opacity(0)

                                    ExerciseStreamRow(
                                        exercise: ex,
                                        snapshot: store.rowSnapshots[ex.name],
                                        isPinned: pinned,
                                        sortMode: store.sortMode
                                    )
                                }
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Theme.canvas)
                                .listRowSeparatorTint(Theme.border)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        requestDelete(ex)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                    Button {
                                        store.togglePin(for: ex.name)
                                    } label: {
                                        Label(pinned ? "Unpin" : "Pin", systemImage: pinned ? "pin.slash" : "pin")
                                    }
                                    .tint(Theme.ink)
                                }
                                .contextMenu {
                                    Button {
                                        store.togglePin(for: ex.name)
                                    } label: {
                                        Label(
                                            pinned ? "Unpin Activity" : "Pin to Top",
                                            systemImage: pinned ? "pin.slash" : "pin"
                                        )
                                    }

                                    Button {
                                        showingReorderSheet = true
                                    } label: {
                                        Label("Custom Reorder...", systemImage: "arrow.up.and.down.text.horizontal")
                                    }

                                    Divider()

                                    Button(role: .destructive) {
                                        requestDelete(ex)
                                    } label: {
                                        Label("Delete Activity", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingNewExercise) {
                NewExerciseSheet(initialName: "") { _ in }
            }
            .sheet(isPresented: $showingReorderSheet) {
                CustomExerciseReorderSheet()
            }
            .confirmationDialog(
                deleteDialogTitle,
                isPresented: Binding(
                    get: { exercisePendingDelete != nil },
                    set: { if !$0 { exercisePendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let target = exercisePendingDelete {
                    Button("Delete \"\(target.name)\"", role: .destructive) {
                        store.deleteExercise(named: target.name)
                        exercisePendingDelete = nil
                    }
                }
                Button("Cancel", role: .cancel) {
                    exercisePendingDelete = nil
                }
            }
        }
    }

    private var deleteDialogTitle: String {
        guard let target = exercisePendingDelete else { return "Delete activity?" }
        let count = store.logCount(for: target.name)
        if count > 0 {
            return "Delete \"\(target.name)\" and all \(count) logged \(count == 1 ? "entry" : "entries")?"
        }
        return "Delete \"\(target.name)\" from your activities?"
    }

    private func requestDelete(_ ex: ExerciseDefinition) {
        if store.logCount(for: ex.name) == 0 {
            store.deleteExercise(named: ex.name)
        } else {
            exercisePendingDelete = ex
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Exercises")
                .font(.system(size: 28, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(Theme.ink)

            Spacer()

            if store.todayLoggedCount > 0 {
                Button {
                    selectedGroup = (selectedGroup == .today) ? .all : .today
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Theme.loggedToday)
                            .frame(width: 6, height: 6)
                        Text("\(store.todayLoggedCount) TODAY")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.ink)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            // Sort Selector Menu
            Menu {
                Section("Sort Exercises By") {
                    ForEach(ExerciseSortMode.allCases) { mode in
                        Button {
                            store.sortMode = mode
                            store.triggerHaptic(.light)
                        } label: {
                            HStack {
                                Text(mode.rawValue)
                                if store.sortMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section {
                    Button {
                        showingReorderSheet = true
                    } label: {
                        Label("Edit Custom Order...", systemImage: "line.3.horizontal")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 11, weight: .semibold))
                    Text(store.sortMode.shortLabel)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            Button {
                showingNewExercise = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 28, height: 28)
                    .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var searchOrQuickLogBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)

                TextField("Filter or type e.g. Bb bench 75 x 1.5", text: $queryText)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.ink)
                    .submitLabel(looksLikeQuickLogCommand ? .done : .search)
                    .onSubmit {
                        if looksLikeQuickLogCommand {
                            submitQuickLine()
                        }
                    }

                if !queryText.isEmpty {
                    if looksLikeQuickLogCommand {
                        Button("Log") {
                            submitQuickLine()
                        }
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.inkInverted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }

                    Button {
                        queryText = ""
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.muted)
                            .padding(4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )

            if let toast = quickLoggedToast {
                Text(toast)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.loggedToday)
                    .padding(.horizontal, 2)
            }
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(ExerciseGroupFilter.allCases) { group in
                    let isSelected = selectedGroup == group
                    Button {
                        selectedGroup = group
                        store.triggerHaptic(.light)
                    } label: {
                        VStack(spacing: 7) {
                            Text(group.rawValue)
                                .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? Theme.ink : Theme.muted)
                            Rectangle()
                                .fill(isSelected ? Theme.ink : Color.clear)
                                .frame(height: 2)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 10) {
            Text(selectedGroup == .today ? "Nothing logged yet today." : "No matching exercises.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.muted)
            if !queryText.isEmpty {
                Button("Create \"\(queryText)\"") {
                    showingNewExercise = true
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.ink)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private func submitQuickLine() {
        guard let entry = QuickLineParser.parse(line: queryText, catalog: store.exercises) else { return }
        store.logExerciseEntry(entry)
        quickLoggedToast = "Logged \(entry.exerciseName)  \(entry.formattedSummary)"
        queryText = ""
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
            quickLoggedToast = nil
        }
    }
}

// MARK: - Individual Setgraph Exercise Row

struct ExerciseStreamRow: View {
    let exercise: ExerciseDefinition
    let snapshot: ExerciseRowSnapshot?
    var isPinned: Bool = false
    var sortMode: ExerciseSortMode = .recent

    var body: some View {
        let loggedToday = snapshot?.loggedTodayEntry != nil
        let displayEntry = snapshot?.loggedTodayEntry ?? snapshot?.latestEntry

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if loggedToday {
                        Circle()
                            .fill(Theme.loggedToday)
                            .frame(width: 6, height: 6)
                    } else if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Theme.muted)
                    }
                    Text(exercise.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                }

                subtitleView(displayEntry: displayEntry, loggedToday: loggedToday)
            }

            Spacer(minLength: 8)

            // Minimalist Inline Sparkline
            if let pts = snapshot?.recentSparkline, pts.count >= 2 {
                MiniSparkline(values: pts)
                    .frame(width: 48, height: 18)
            }

            // Tabular Monospace Weight × Sets Badge
            if let entry = displayEntry {
                Text(compactBadgeString(for: entry))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(loggedToday ? Theme.inkInverted : Theme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(minWidth: 68, alignment: .trailing)
                    .background(
                        loggedToday ? Theme.ink : Theme.subtleFill,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
            } else {
                Text("—")
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                    .frame(minWidth: 68, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func subtitleView(displayEntry: WorkoutEntry?, loggedToday: Bool) -> some View {
        if loggedToday {
            if let note = displayEntry?.notes, !note.isEmpty {
                Text("Today · \(note)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            } else {
                Text("Logged today")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.loggedToday)
            }
        } else if sortMode == .frequent, let total = snapshot?.totalSessions, total > 0 {
            if let note = snapshot?.latestEntry?.notes, !note.isEmpty {
                Text("\(total)× logged · \(note)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            } else {
                Text("\(total)× logged · \(snapshot?.latestShortDate ?? exercise.equipment)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
        } else if sortMode == .heaviest, let maxW = snapshot?.maxWeight, maxW > 0 {
            Text("Peak \(NumberFormatters.clean(maxW)) · \(snapshot?.latestShortDate ?? exercise.equipment)")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        } else if let note = snapshot?.latestEntry?.notes, !note.isEmpty, let dt = snapshot?.latestShortDate {
            Text("\(dt) · \(note)")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        } else if let dt = snapshot?.latestShortDate {
            Text("\(dt) · \(exercise.equipment)")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        } else {
            Text(exercise.equipment)
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
        }
    }

    private func compactBadgeString(for entry: WorkoutEntry) -> String {
        if entry.isCardio {
            if let dur = entry.durationMinutes, dur > 0 {
                return "\(NumberFormatters.clean(dur))m"
            }
            if entry.weight > 0 {
                return "\(NumberFormatters.clean(entry.weight))fl"
            }
            return "Done"
        }
        let w = entry.weight > 0 ? NumberFormatters.clean(entry.weight) : "BW"
        let s = NumberFormatters.clean(entry.sets)
        return "\(w)×\(s)"
    }
}

struct MiniSparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let minVal = values.min() ?? 0
            let maxVal = values.max() ?? 1
            let span = max(maxVal - minVal, 1.0)
            let w = geo.size.width
            let h = geo.size.height

            let coords: [CGPoint] = values.enumerated().map { idx, val in
                let x = w * CGFloat(idx) / CGFloat(max(values.count - 1, 1))
                let normalized = (val - minVal) / span
                let y = h - (CGFloat(normalized) * (h - 4) + 2)
                return CGPoint(x: x, y: y)
            }

            ZStack {
                Path { path in
                    guard let first = coords.first else { return }
                    path.move(to: first)
                    for pt in coords.dropFirst() {
                        path.addLine(to: pt)
                    }
                }
                .stroke(Theme.ink.opacity(0.65), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))

                if let last = coords.last {
                    Circle()
                        .fill(Theme.ink)
                        .frame(width: 3.5, height: 3.5)
                        .position(last)
                }
            }
        }
    }
}

// MARK: - Drag-and-Drop Custom Reorder Sheet

struct CustomExerciseReorderSheet: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.customExerciseOrder, id: \.self) { name in
                    HStack {
                        Text(name)
                            .font(.system(size: 15, weight: .medium))
                        Spacer()
                        if let cat = store.exercises.first(where: { $0.name == name })?.category {
                            Text(cat.uppercased())
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onMove { from, to in
                    store.moveCustomOrder(fromOffsets: from, toOffset: to)
                }
                .onDelete { offsets in
                    let names = offsets.map { store.customExerciseOrder[$0] }
                    for name in names {
                        store.deleteExercise(named: name)
                    }
                }
            }
            .listStyle(.plain)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Custom Exercise Order")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        store.sortMode = .custom
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }
}
