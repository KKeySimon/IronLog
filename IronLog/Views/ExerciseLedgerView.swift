import Charts
import SwiftUI

enum LedgerRange: String, CaseIterable, Identifiable {
    case threeMonths = "3M"
    case oneYear = "1Y"
    case all = "All"

    var id: String { rawValue }

    var days: Int? {
        switch self {
        case .threeMonths: return 90
        case .oneYear: return 365
        case .all: return nil
        }
    }
}

enum LedgerMetric: String, CaseIterable, Identifiable {
    case weight = "Weight"
    case workload = "Weight × Sets"

    var id: String { rawValue }
}

struct EditingLedgerItem: Identifiable {
    var id: String { entry.id }
    var workoutID: String
    var sessionDate: String
    var entry: WorkoutEntry
}

struct ExerciseLedgerView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let exercise: ExerciseDefinition

    @State private var weight: Double = 0
    @State private var weightText: String = "0"
    @State private var sets: Double = 1.0
    @State private var durationText: String = ""
    @State private var noteText: String = ""
    @State private var logDate: Date = Date()
    @State private var autoStartRest: Bool = false
    @State private var justLoggedFeedback: Bool = false

    @State private var chartRange: LedgerRange = .all
    @State private var chartMetric: LedgerMetric = .weight
    @State private var scrubbedDate: Date?
    @State private var editingItem: EditingLedgerItem?
    @State private var confirmDeleteExercise = false
    @FocusState private var weightFieldFocused: Bool

    private let quickSetValues: [Double] = [0.5, 1, 1.5, 2, 2.5, 3]

    var body: some View {
        let stats = store.exerciseStats(for: exercise.name)
        let ledger = store.ledgerEntries(for: exercise.name)
        let lastPerf = ledger.first
        let chartPoints = filteredChartPoints(from: stats.points)
        let scrubbedPoint = nearestPoint(to: scrubbedDate, in: chartPoints)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // Title & Trajectory Header
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("\(exercise.category.uppercased()) · \(exercise.equipment.uppercased())")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .kerning(0.7)
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        if let first = stats.firstPoint, let best = stats.bestWeightPoint, best.weight > 0 {
                            Text("\(NumberFormatters.clean(first.weight)) → \(NumberFormatters.clean(best.weight))")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.ink)
                        }
                    }

                    Text(exercise.name)
                        .font(.system(size: 24, weight: .bold))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.ink)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)

                // 1. Instant Inline Logger Card
                inlineLoggerPanel(lastPerf: lastPerf)
                    .padding(.horizontal, 16)

                // 2. Minimalist Editorial Progress Chart
                if !stats.points.isEmpty {
                    editorialChartPanel(stats: stats, points: chartPoints, scrubbed: scrubbedPoint)
                        .padding(.horizontal, 16)
                }

                // 3. Chronological Monospace Set Ledger
                ledgerSection(rows: ledger, bestWeight: stats.bestWeightPoint?.weight ?? 0)
            }
            .padding(.bottom, 32)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Section("Rest Timer") {
                        Button("Start 60s Rest") { store.startRestTimer(seconds: 60) }
                        Button("Start 90s Rest") { store.startRestTimer(seconds: 90) }
                        Button("Start 2m Rest") { store.startRestTimer(seconds: 120) }
                        Button("Start 3m Rest") { store.startRestTimer(seconds: 180) }
                        Toggle("Auto-start 90s rest on log", isOn: $autoStartRest)
                    }

                    Section {
                        Button {
                            store.togglePin(for: exercise.name)
                        } label: {
                            Label(
                                store.isPinned(exercise.name) ? "Unpin Activity" : "Pin to Top",
                                systemImage: store.isPinned(exercise.name) ? "pin.slash" : "pin"
                            )
                        }

                        Button(role: .destructive) {
                            confirmDeleteExercise = true
                        } label: {
                            Label("Delete Activity...", systemImage: "trash")
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        if store.restSecondsRemaining > 0 {
                            Image(systemName: "timer")
                                .font(.system(size: 12, weight: .semibold))
                            Text(String(format: "%d:%02d", store.restSecondsRemaining / 60, store.restSecondsRemaining % 60))
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                        } else {
                            Image(systemName: "ellipsis.circle")
                                .font(.system(size: 16, weight: .medium))
                        }
                    }
                    .foregroundStyle(Theme.ink)
                }
            }
        }
        .confirmationDialog(
            "Delete \"\(exercise.name)\" and all \(ledger.count) logged \(ledger.count == 1 ? "entry" : "entries")?",
            isPresented: $confirmDeleteExercise,
            titleVisibility: .visible
        ) {
            Button("Delete Activity", role: .destructive) {
                store.deleteExercise(named: exercise.name)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $editingItem) { item in
            EditHistoricalEntrySheet(item: item)
        }
        .onAppear {
            if let prev = lastPerf?.entry {
                setWeight(prev.weight)
                sets = prev.sets
                if let dur = prev.durationMinutes {
                    durationText = NumberFormatters.clean(dur)
                }
            }
        }
    }

    // MARK: - Inline Logger

    private func inlineLoggerPanel(lastPerf: (session: WorkoutSession, entry: WorkoutEntry)?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Previous Session & Note Context
            if let lastPerf {
                HStack(alignment: .firstTextBaseline) {
                    Text("LAST (\(lastPerf.session.shortDisplayDate.uppercased()))  \(lastPerf.entry.formattedSummary)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if let prevNote = lastPerf.entry.notes, !prevNote.isEmpty {
                        Text(prevNote)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                    }
                }
                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)
            }

            if exercise.isCardio {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("MINUTES")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .kerning(0.8)
                            .foregroundStyle(Theme.muted)
                        TextField("15", text: $durationText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.ink)
                            .padding(10)
                            .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("FLOORS / DIST")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .kerning(0.8)
                            .foregroundStyle(Theme.muted)
                        TextField("0", text: $weightText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.ink)
                            .padding(10)
                            .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))
                            .onChange(of: weightText) { _, val in
                                if let d = Double(val) { weight = max(0, d) }
                            }
                    }
                }
            } else {
                // Weight & Sets Controls
                HStack(spacing: 10) {
                    // Weight Column
                    VStack(alignment: .leading, spacing: 5) {
                        Text("WEIGHT")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .kerning(0.8)
                            .foregroundStyle(Theme.muted)

                        HStack(spacing: 0) {
                            Button {
                                adjustWeight(-2.5)
                            } label: {
                                Text("−")
                                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 34, height: 42)
                            }
                            .buttonStyle(.plain)

                            TextField("0", text: $weightText)
                                .focused($weightFieldFocused)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.center)
                                .font(.system(size: 20, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .onChange(of: weightText) { _, newValue in
                                    if let d = Double(newValue) {
                                        weight = max(0, d)
                                    } else if newValue.isEmpty {
                                        weight = 0
                                    }
                                }

                            Button {
                                adjustWeight(2.5)
                            } label: {
                                Text("+")
                                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 34, height: 42)
                            }
                            .buttonStyle(.plain)
                        }
                        .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))
                    }

                    // Sets Column
                    VStack(alignment: .leading, spacing: 5) {
                        Text("SETS")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .kerning(0.8)
                            .foregroundStyle(Theme.muted)

                        HStack(spacing: 0) {
                            Button {
                                sets = max(0.25, sets - 0.25)
                                store.triggerHaptic(.light)
                            } label: {
                                Text("−")
                                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 34, height: 42)
                            }
                            .buttonStyle(.plain)

                            Text(NumberFormatters.clean(sets))
                                .font(.system(size: 20, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 42)

                            Button {
                                sets += 0.25
                                store.triggerHaptic(.light)
                            } label: {
                                Text("+")
                                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 34, height: 42)
                            }
                            .buttonStyle(.plain)
                        }
                        .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))
                    }
                }

                // Quick Fractional Set Strip
                HStack(spacing: 6) {
                    ForEach(quickSetValues, id: \.self) { val in
                        let selected = abs(sets - val) < 0.01
                        Button {
                            sets = val
                            store.triggerHaptic(.light)
                        } label: {
                            Text("×\(NumberFormatters.clean(val))")
                                .font(.system(size: 12, weight: selected ? .bold : .medium, design: .monospaced))
                                .foregroundStyle(selected ? Theme.inkInverted : Theme.ink)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    selected ? Theme.ink : Theme.subtleFill,
                                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Quiet Note Input + Quick Chips
            HStack(spacing: 8) {
                TextField("Note (e.g. try \(NumberFormatters.clean(weight + 2.5)), stay)", text: $noteText)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink)

                if !exercise.isCardio && noteText.isEmpty {
                    Button("try \(NumberFormatters.clean(weight + 2.5))") {
                        noteText = "try \(NumberFormatters.clean(weight + 2.5))"
                    }
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .buttonStyle(.plain)
                } else if !noteText.isEmpty {
                    Button {
                        noteText = ""
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))

            // Solid Carbon Ink Log Button + Optional Date Picker
            HStack(spacing: 10) {
                Button {
                    weightFieldFocused = false
                    commitLog()
                } label: {
                    HStack(spacing: 6) {
                        if justLoggedFeedback {
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .bold))
                            Text("Logged")
                                .font(.system(size: 14, weight: .bold))
                        } else {
                            Text(logButtonTitle)
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                        }
                    }
                    .foregroundStyle(Theme.inkInverted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        justLoggedFeedback ? Theme.loggedToday : Theme.ink,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                }
                .buttonStyle(.plain)

                DatePicker("", selection: $logDate, displayedComponents: .date)
                    .labelsHidden()
                    .tint(Theme.ink)
            }
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private var logButtonTitle: String {
        if exercise.isCardio {
            return "Log Cardio"
        }
        let w = (Double(weightText) ?? weight)
        let wStr = w > 0 ? NumberFormatters.clean(w) : "BW"
        return "Log \(wStr) × \(NumberFormatters.clean(sets))"
    }

    // MARK: - Editorial Chart

    private func editorialChartPanel(
        stats: ExerciseSummaryStats,
        points: [ExerciseHistoryPoint],
        scrubbed: ExerciseHistoryPoint?
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top Controls Row
            HStack {
                HStack(spacing: 12) {
                    ForEach(LedgerMetric.allCases) { m in
                        let active = chartMetric == m
                        Button {
                            chartMetric = m
                        } label: {
                            Text(m.rawValue.uppercased())
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .kerning(0.6)
                                .foregroundStyle(active ? Theme.ink : Theme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                HStack(spacing: 10) {
                    ForEach(LedgerRange.allCases) { r in
                        let active = chartRange == r
                        Button {
                            chartRange = r
                            scrubbedDate = nil
                        } label: {
                            Text(r.rawValue)
                                .font(.system(size: 11, weight: active ? .bold : .medium, design: .monospaced))
                                .foregroundStyle(active ? Theme.ink : Theme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Monospace Telemetry Readout
            if let scrubbed {
                HStack(spacing: 10) {
                    Text(scrubbed.isoDate)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.muted)
                    Text("\(NumberFormatters.clean(scrubbed.weight)) × \(NumberFormatters.clean(scrubbed.sets))")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                    if let n = scrubbed.notes, !n.isEmpty {
                        Text(n)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    Spacer()
                }
            } else {
                HStack(spacing: 18) {
                    metricPair(label: "PEAK", value: stats.bestWeightPoint.map { "\(NumberFormatters.clean($0.weight))×\(NumberFormatters.clean($0.sets))" } ?? "—")
                    metricPair(label: "LATEST", value: stats.latestPoint.map { "\(NumberFormatters.clean($0.weight))×\(NumberFormatters.clean($0.sets))" } ?? "—")
                    metricPair(label: "LOGS", value: "\(stats.sessionCount)")
                    Spacer()
                }
            }

            if points.isEmpty {
                HStack {
                    Text("No entries in \(chartRange.rawValue) window.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                    Button("Show All") { chartRange = .all }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
                .frame(height: 160)
            } else {
                Chart {
                    ForEach(points) { pt in
                        let yVal = chartMetric == .weight ? pt.weight : pt.workload
                        LineMark(
                            x: .value("Date", pt.date),
                            y: .value(chartMetric.rawValue, yVal)
                        )
                        .interpolationMethod(.linear)
                        .lineStyle(StrokeStyle(lineWidth: 1.75))
                        .foregroundStyle(Theme.ink)

                        if points.count <= 30 || pt.id == points.last?.id || pt.id == stats.bestWeightPoint?.id {
                            PointMark(
                                x: .value("Date", pt.date),
                                y: .value(chartMetric.rawValue, yVal)
                            )
                            .symbolSize(pt.id == points.last?.id ? 32 : 16)
                            .foregroundStyle(Theme.ink)
                        }
                    }

                    if let scrubbed {
                        RuleMark(x: .value("Selected", scrubbed.date))
                            .foregroundStyle(Theme.muted.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Theme.border)
                        AxisValueLabel()
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Theme.border)
                        AxisValueLabel()
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .chartXSelection(value: $scrubbedDate)
                .frame(height: 185)
            }
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private func metricPair(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .kerning(0.7)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.ink)
        }
    }

    // MARK: - Monospace History Ledger

    private func ledgerSection(rows: [(session: WorkoutSession, entry: WorkoutEntry)], bestWeight: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("HISTORY")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .kerning(0.8)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text("\(rows.count) ENTRIES")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            Rectangle()
                .fill(Theme.border)
                .frame(height: 1)

            LazyVStack(spacing: 0) {
                ForEach(rows, id: \.entry.id) { item in
                    let isPeak = !item.entry.isCardio && bestWeight > 0 && item.entry.weight >= bestWeight

                    Button {
                        editingItem = EditingLedgerItem(
                            workoutID: item.session.id,
                            sessionDate: item.session.date,
                            entry: item.entry
                        )
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Text(item.session.isEstimatedDate ? "~\(item.session.date)" : item.session.date)
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .foregroundStyle(Theme.muted)
                                .frame(width: 88, alignment: .leading)

                            Text(item.entry.formattedSummary)
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.ink)

                            if isPeak {
                                Text("PR")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 3))
                                    .foregroundStyle(Theme.ink)
                            }

                            if let note = item.entry.notes, !note.isEmpty {
                                Text(note)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }

                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            editingItem = EditingLedgerItem(
                                workoutID: item.session.id,
                                sessionDate: item.session.date,
                                entry: item.entry
                            )
                        } label: {
                            Label("Edit Entry", systemImage: "pencil")
                        }

                        Button(role: .destructive) {
                            store.deleteEntry(entryID: item.entry.id, fromWorkoutID: item.session.id)
                        } label: {
                            Label("Delete Entry", systemImage: "trash")
                        }
                    }

                    Rectangle()
                        .fill(Theme.border)
                        .frame(height: 1)
                        .padding(.leading, 16)
                }
            }
        }
    }

    // MARK: - Actions & Helpers

    private func setWeight(_ val: Double) {
        weight = max(0, val)
        weightText = NumberFormatters.clean(weight)
    }

    private func adjustWeight(_ delta: Double) {
        setWeight(max(0, weight + delta))
        store.triggerHaptic(.light)
    }

    private func commitLog() {
        let finalWeight = Double(weightText) ?? weight
        let finalDuration = Double(durationText.trimmingCharacters(in: .whitespaces))
        let cleanNote = noteText.trimmingCharacters(in: .whitespacesAndNewlines)

        let entry = WorkoutEntry(
            exerciseName: exercise.name,
            category: exercise.category,
            equipment: exercise.equipment,
            isCardio: exercise.isCardio,
            weight: max(0, finalWeight),
            sets: max(0.25, sets),
            durationMinutes: finalDuration,
            notes: cleanNote.isEmpty ? nil : cleanNote
        )

        store.logExerciseEntry(entry, on: logDate)
        noteText = ""
        if autoStartRest && !exercise.isCardio {
            store.startRestTimer(seconds: 90)
        }

        justLoggedFeedback = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            justLoggedFeedback = false
        }
    }

    private func filteredChartPoints(from all: [ExerciseHistoryPoint]) -> [ExerciseHistoryPoint] {
        guard let span = chartRange.days else { return all }
        let anchor = store.workouts.first?.parsedDate ?? Date()
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -span, to: anchor) else { return all }
        return all.filter { $0.date >= cutoff }
    }

    private func nearestPoint(to target: Date?, in points: [ExerciseHistoryPoint]) -> ExerciseHistoryPoint? {
        guard let target, !points.isEmpty else { return nil }
        return points.min {
            abs($0.date.timeIntervalSince(target)) < abs($1.date.timeIntervalSince(target))
        }
    }
}

// MARK: - Clean Historical Entry Edit Sheet

struct EditHistoricalEntrySheet: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let item: EditingLedgerItem

    @State private var weightText: String = ""
    @State private var setsText: String = ""
    @State private var notesText: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Entry (\(item.sessionDate))") {
                    LabeledContent("Weight") {
                        TextField("0", text: $weightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.body, design: .monospaced))
                    }
                    LabeledContent("Sets") {
                        TextField("1", text: $setsText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.body, design: .monospaced))
                    }
                    TextField("Notes", text: $notesText)
                }

                Section {
                    Button(role: .destructive) {
                        store.deleteEntry(entryID: item.entry.id, fromWorkoutID: item.workoutID)
                        dismiss()
                    } label: {
                        Text("Delete Entry")
                    }
                }
            }
            .navigationTitle(item.entry.exerciseName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var updated = item.entry
                        if let w = Double(weightText) { updated.weight = max(0, w) }
                        if let s = Double(setsText) { updated.sets = max(0.25, s) }
                        let clean = notesText.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.notes = clean.isEmpty ? nil : clean
                        store.updateEntry(updated, inWorkoutID: item.workoutID)
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                weightText = NumberFormatters.clean(item.entry.weight)
                setsText = NumberFormatters.clean(item.entry.sets)
                notesText = item.entry.notes ?? ""
            }
        }
        .presentationDetents([.medium])
    }
}

struct NewExerciseSheet: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let initialName: String
    var onCreated: (ExerciseDefinition) -> Void

    @State private var name: String = ""
    @State private var category: MuscleCategory = .chest
    @State private var equipment: String = "Dumbbell"

    private let equipmentOptions = ["Barbell", "Dumbbell", "Cable", "Machine", "Smith Machine", "EZ-Bar", "Bodyweight", "Cardio"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Exercise Name", text: $name)
                        .textInputAutocapitalization(.words)
                    Picker("Muscle Group", selection: $category) {
                        ForEach(MuscleCategory.allCases) { cat in
                            Text(cat.rawValue).tag(cat)
                        }
                    }
                    Picker("Equipment", selection: $equipment) {
                        ForEach(equipmentOptions, id: \.self) { eq in
                            Text(eq).tag(eq)
                        }
                    }
                }
            }
            .navigationTitle("New Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let def = store.addCustomExercise(name: name, category: category, equipment: equipment)
                        dismiss()
                        onCreated(def)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                name = initialName
            }
        }
        .presentationDetents([.medium])
    }
}
