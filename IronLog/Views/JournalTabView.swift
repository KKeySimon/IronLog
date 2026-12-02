import SwiftUI

struct JournalTabView: View {
    @Environment(WorkoutStore.self) private var store

    @State private var searchText: String = ""
    @State private var selectedYear: Int? = nil
    @State private var editingSession: WorkoutSession?

    private let years = [2026, 2025, 2024, 2023]

    private var filteredWorkouts: [WorkoutSession] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.workouts.filter { w in
            if let yr = selectedYear, w.year != yr { return false }
            if !q.isEmpty {
                let inMeta = w.title.lowercased().contains(q) || w.date.contains(q) || (w.notes?.lowercased().contains(q) ?? false)
                let inEntries = w.entries.contains {
                    $0.exerciseName.lowercased().contains(q) ||
                    ($0.notes?.lowercased().contains(q) ?? false) ||
                    NumberFormatters.clean($0.weight) == q
                }
                return inMeta || inEntries
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Header
                HStack(alignment: .firstTextBaseline) {
                    Text("Journal")
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.6)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text("\(filteredWorkouts.count) SESSIONS")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .kerning(0.7)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 10)

                // Search Bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.muted)
                    TextField("Search journal...", text: $searchText)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.ink)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Theme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

                // Year Underline Strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 18) {
                        yearTab(label: "All", year: nil)
                        ForEach(years, id: \.self) { yr in
                            yearTab(label: String(yr), year: yr)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        // 16-week monochrome consistency grid when unfiltered
                        if searchText.isEmpty && selectedYear == nil {
                            ConsistencyGridStrip(workouts: store.workouts)
                                .padding(16)
                            Rectangle()
                                .fill(Theme.border)
                                .frame(height: 1)
                        }

                        ForEach(filteredWorkouts) { session in
                            JournalDayBlock(
                                session: session,
                                exercisesCatalog: store.exercises,
                                onEditDay: { editingSession = session }
                            )

                            Rectangle()
                                .fill(Theme.border)
                                .frame(height: 1)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editingSession) { session in
                JournalSessionEditSheet(session: session)
            }
        }
    }

    private func yearTab(label: String, year: Int?) -> some View {
        let isSelected = selectedYear == year
        return Button {
            selectedYear = year
            store.triggerHaptic(.light)
        } label: {
            VStack(spacing: 7) {
                Text(label)
                    .font(.system(size: 13, weight: isSelected ? .bold : .medium, design: year != nil ? .monospaced : .default))
                    .foregroundStyle(isSelected ? Theme.ink : Theme.muted)
                Rectangle()
                    .fill(isSelected ? Theme.ink : Color.clear)
                    .frame(height: 2)
            }
        }
        .buttonStyle(.plain)
    }
}

struct JournalDayBlock: View {
    @Environment(WorkoutStore.self) private var store
    let session: WorkoutSession
    let exercisesCatalog: [ExerciseDefinition]
    var onEditDay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(session.isEstimatedDate ? "~\(session.date)" : session.date)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.ink)

                Text("·")
                    .foregroundStyle(Theme.muted)

                Text(session.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)

                Spacer()

                Button("Edit") {
                    onEditDay()
                }
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.muted)
                .buttonStyle(.plain)
            }

            VStack(spacing: 5) {
                ForEach(session.entries) { entry in
                    let def = exercisesCatalog.first(where: { $0.name == entry.exerciseName })
                        ?? ExerciseDefinition(name: entry.exerciseName, category: entry.category, equipment: entry.equipment, isCardio: entry.isCardio)

                    NavigationLink {
                        ExerciseLedgerView(exercise: def)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(entry.exerciseName)
                                .font(.system(size: 14, weight: .regular))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)

                            if let note = entry.notes, !note.isEmpty {
                                Text("(\(note))")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            Text(entry.formattedSummary)
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Theme.ink)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteEntry(entryID: entry.id, fromWorkoutID: session.id)
                        } label: {
                            Label("Delete Entry", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

/// Minimalist 18-week x 7-day monochrome dot-matrix grid anchored to the latest workout date
struct ConsistencyGridStrip: View {
    let workouts: [WorkoutSession]

    private let weeks = 18
    private let cal = Calendar.current

    var body: some View {
        let dateCounts = workoutSetCountsByDate()
        let anchor = workouts.first?.parsedDate ?? Date()
        let gridDates = buildGridDates(anchor: anchor)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("RECENT CONSISTENCY (18 WEEKS)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .kerning(0.7)
                    .foregroundStyle(Theme.muted)
                Spacer()
            }

            HStack(spacing: 4) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { d in
                            let iso = gridDates[w][d]
                            let sets = dateCounts[iso] ?? 0
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(cellColor(for: sets))
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
        }
    }

    private func cellColor(for sets: Double) -> Color {
        if sets <= 0 { return Theme.subtleFill }
        if sets < 4 { return Theme.ink.opacity(0.45) }
        if sets < 7 { return Theme.ink.opacity(0.72) }
        return Theme.ink
    }

    private func workoutSetCountsByDate() -> [String: Double] {
        var map: [String: Double] = [:]
        for w in workouts {
            map[w.date, default: 0] += max(w.totalSets, 1)
        }
        return map
    }

    private func buildGridDates(anchor: Date) -> [[String]] {
        let weekday = cal.component(.weekday, from: anchor) // 1 = Sun
        let endOfWeek = cal.date(byAdding: .day, value: 7 - weekday, to: anchor) ?? anchor
        let totalDays = weeks * 7
        let startDate = cal.date(byAdding: .day, value: -(totalDays - 1), to: endOfWeek) ?? anchor

        var cols: [[String]] = []
        for w in 0..<weeks {
            var col: [String] = []
            for d in 0..<7 {
                let offset = w * 7 + d
                let date = cal.date(byAdding: .day, value: offset, to: startDate) ?? anchor
                col.append(DateFormatters.isoString(from: date))
            }
            cols.append(col)
        }
        return cols
    }
}

struct JournalSessionEditSheet: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let session: WorkoutSession

    @State private var title: String = ""
    @State private var date: Date = Date()
    @State private var notes: String = ""
    @State private var confirmDelete = false

    private var liveSession: WorkoutSession? {
        store.workouts.first(where: { $0.id == session.id })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Session") {
                    TextField("Title", text: $title)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Notes", text: $notes)
                }

                if let live = liveSession, !live.entries.isEmpty {
                    Section("Entries (Swipe to Remove)") {
                        ForEach(live.entries) { e in
                            HStack {
                                Text(e.exerciseName)
                                Spacer()
                                Text(e.formattedSummary)
                                    .font(.system(.subheadline, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                store.deleteEntry(entryID: live.entries[idx].id, fromWorkoutID: live.id)
                            }
                        }
                    }
                }

                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Text("Delete Entire Day")
                    }
                }
            }
            .navigationTitle("Edit Day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.updateWorkoutMeta(
                            workoutID: session.id,
                            title: title,
                            isoDate: DateFormatters.isoString(from: date),
                            notes: notes
                        )
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .confirmationDialog("Delete this session?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Session", role: .destructive) {
                    store.deleteWorkout(id: session.id)
                    dismiss()
                }
            }
            .onAppear {
                title = session.title
                date = session.parsedDate
                notes = session.notes ?? ""
            }
        }
    }
}
