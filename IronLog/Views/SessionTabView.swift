import SwiftUI

enum SessionInputStyle: String, CaseIterable, Identifiable {
    case rows = "Rows"
    case text = "Notes"

    var id: String { rawValue }
}

struct SessionTabView: View {
    @Environment(WorkoutStore.self) private var store

    @State private var inputStyle: SessionInputStyle = .rows
    @State private var sessionDate: Date = Date()
    @State private var focusedRowID: String?
    @State private var expandedNoteRowIDs: Set<String> = []
    @State private var pendingReviewBatch: ReviewBatchPayload?
    @State private var savedBannerText: String?

    private var nonEmptyRowAnalyses: [(rowIndex: Int, analysis: DraftLineAnalysis)] {
        store.sessionDraftRows.enumerated().compactMap { idx, row in
            guard let a = FuzzyExerciseMatcher.analyzeStructuredRow(
                row: row,
                rowNumber: idx + 1,
                catalog: store.exercises,
                snapshots: store.rowSnapshots,
                learnedAliases: store.learnedAliases
            ) else { return nil }
            return (idx, a)
        }
    }

    private var textModeAnalyses: [DraftLineAnalysis] {
        FuzzyExerciseMatcher.analyzeDraft(
            text: store.sessionDraftText,
            catalog: store.exercises,
            snapshots: store.rowSnapshots,
            learnedAliases: store.learnedAliases
        )
    }

    private var readyCount: Int {
        inputStyle == .rows ? nonEmptyRowAnalyses.count : textModeAnalyses.count
    }

    private var loggedForSelectedDate: WorkoutSession? {
        let iso = DateFormatters.isoString(from: sessionDate)
        return store.workouts.first(where: { $0.date == iso })
    }

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            VStack(spacing: 0) {
                headerBar

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if let savedBannerText {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Theme.loggedToday)
                                Text(savedBannerText)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 7))
                            .padding(.horizontal, 16)
                        }

                        if inputStyle == .rows {
                            structuredRowsCard
                        } else {
                            notesTextCard(draftText: $bindableStore.sessionDraftText)
                        }

                        // Quick Pre-fill from Recent Split when empty
                        if readyCount == 0 {
                            quickSplitPrefillStrip
                        }

                        // Primary Save Session Button
                        if readyCount > 0 {
                            Button {
                                focusedRowID = nil
                                handleSaveTapped()
                            } label: {
                                HStack(spacing: 8) {
                                    Text("Save Session (\(readyCount) \(readyCount == 1 ? "exercise" : "exercises"))")
                                        .font(.system(size: 15, weight: .bold))
                                }
                                .foregroundStyle(Theme.inkInverted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Theme.ink, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 16)
                        }

                        // Already Logged on Selected Date
                        if let existing = loggedForSelectedDate, !existing.entries.isEmpty {
                            loggedTodaySection(existing)
                        }
                    }
                    .padding(.vertical, 16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $pendingReviewBatch) { payload in
                SessionAutocorrectSheet(payload: payload) { confirmedEntries, aliasesToLearn in
                    for (raw, target) in aliasesToLearn {
                        store.learnAlias(rawTypedName: raw, targetExerciseName: target)
                    }
                    commitFinalEntries(confirmedEntries)
                }
            }
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 10) {
            Text("Session")
                .font(.system(size: 28, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(Theme.ink)

            Spacer()

            // Date selector
            DatePicker("", selection: $sessionDate, displayedComponents: .date)
                .labelsHidden()
                .tint(Theme.ink)
                .scaleEffect(0.92)

            // Rows vs Freeform Notes toggle
            HStack(spacing: 0) {
                ForEach(SessionInputStyle.allCases) { style in
                    let active = inputStyle == style
                    Button {
                        switchInputStyle(to: style)
                    } label: {
                        Text(style.rawValue)
                            .font(.system(size: 11, weight: active ? .bold : .medium, design: .monospaced))
                            .foregroundStyle(active ? Theme.inkInverted : Theme.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(active ? Theme.ink : Color.clear, in: RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 7))

            // Rest Timer & Clear Menu
            Menu {
                Section("Rest Timer") {
                    Button("Rest 60s") { store.startRestTimer(seconds: 60) }
                    Button("Rest 90s") { store.startRestTimer(seconds: 90) }
                    Button("Rest 2m") { store.startRestTimer(seconds: 120) }
                    Button("Rest 3m") { store.startRestTimer(seconds: 180) }
                }
                if readyCount > 0 {
                    Section {
                        Button("Clear Draft", role: .destructive) {
                            clearDraft()
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 28, height: 28)
                    .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - Structured Multi-Row Session Card

    private var structuredRowsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Column Headers
            HStack(spacing: 8) {
                Text("EXERCISE")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("WT")
                    .frame(width: 62, alignment: .center)
                Text("SETS")
                    .frame(width: 54, alignment: .center)
                Color.clear.frame(width: 22)
            }
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .kerning(0.7)
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)

            Rectangle().fill(Theme.border).frame(height: 1)

            ForEach(Array(store.sessionDraftRows.enumerated()), id: \.element.id) { idx, row in
                SessionRowEditor(
                    row: Binding(
                        get: {
                            guard idx < store.sessionDraftRows.count else { return row }
                            return store.sessionDraftRows[idx]
                        },
                        set: { updated in
                            guard idx < store.sessionDraftRows.count else { return }
                            store.sessionDraftRows[idx] = updated
                        }
                    ),
                    rowNumber: idx + 1,
                    isNameFocused: focusedRowID == row.id,
                    showNoteField: expandedNoteRowIDs.contains(row.id) || !row.noteText.isEmpty,
                    canRemove: store.sessionDraftRows.count > 1 || !row.exerciseInput.isEmpty,
                    onFocusChanged: { focused in
                        if focused {
                            focusedRowID = row.id
                        } else if focusedRowID == row.id {
                            focusedRowID = nil
                        }
                    },
                    onToggleNote: {
                        if expandedNoteRowIDs.contains(row.id) {
                            expandedNoteRowIDs.remove(row.id)
                        } else {
                            expandedNoteRowIDs.insert(row.id)
                        }
                    },
                    onSubmitExerciseField: {
                        if idx == store.sessionDraftRows.count - 1 {
                            addEmptyRow()
                        }
                    },
                    onRemove: {
                        removeRow(id: row.id)
                    }
                )

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)
            }

            // + Add Exercise Row Button
            Button {
                addEmptyRow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                    Text("Add Exercise")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .padding(.horizontal, 16)
    }

    // MARK: - Freeform Notes Mode Card

    private func notesTextCard(draftText: Binding<String>) -> some View {
        let preview = textModeAnalyses

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("ONE EXERCISE PER LINE")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .kerning(0.7)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Text("e.g. Bb bench 75 x 1.5 (try 80)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)

                Rectangle().fill(Theme.border).frame(height: 1)

                ZStack(alignment: .topLeading) {
                    if draftText.wrappedValue.isEmpty {
                        Text("Bb bench press 75 x 1.5 (try 80)\nIncline bb 55 x 1\nLat pulldown 70 x 1.5\nSeated row 65 x 1")
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundStyle(Theme.muted.opacity(0.5))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 14)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: draftText)
                        .scrollContentBackground(.hidden)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                        .frame(minHeight: 165)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
            }
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border, lineWidth: 1))

            // Live Parsed Preview
            if !preview.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("LIVE PREVIEW")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .kerning(0.7)
                        .foregroundStyle(Theme.muted)

                    ForEach(preview) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.confidence.requiresConfirmation ? "questionmark.circle" : "checkmark.circle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(item.confidence.requiresConfirmation ? Theme.muted : Theme.loggedToday)

                            Text(item.topMatch?.name ?? item.parsedEntry.exerciseName)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)

                            if item.confidence.requiresConfirmation {
                                Text("ask on save")
                                    .font(.system(size: 10, design: .monospaced))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 4))
                                    .foregroundStyle(Theme.muted)
                            }

                            Spacer()

                            Text(item.parsedEntry.formattedSummary)
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.ink)
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Quick Split Pre-fill

    private var quickSplitPrefillStrip: some View {
        let splits = [
            "Push (Chest & Shoulders)",
            "Pull (Back & Biceps)",
            "Shoulders & Arms",
            "Legs"
        ]

        return VStack(alignment: .leading, spacing: 8) {
            Text("LOAD LAST SPLIT TEMPLATE")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .kerning(0.7)
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(splits, id: \.self) { splitTitle in
                        if let prevSession = store.workouts.first(where: { $0.title == splitTitle && !$0.entries.isEmpty }) {
                            Button {
                                loadSplitIntoDraft(prevSession)
                            } label: {
                                Text(shortSplitLabel(splitTitle))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func shortSplitLabel(_ full: String) -> String {
        if full.hasPrefix("Push") { return "Last Push" }
        if full.hasPrefix("Pull") { return "Last Pull" }
        if full.hasPrefix("Shoulders") { return "Last Shoulders & Arms" }
        return "Last \(full)"
    }

    // MARK: - Logged on Date Section

    private func loggedTodaySection(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("SAVED FOR \(session.shortDisplayDate.uppercased())")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .kerning(0.8)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text(session.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            Rectangle().fill(Theme.border).frame(height: 1)

            ForEach(session.entries) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle()
                        .fill(Theme.loggedToday)
                        .frame(width: 6, height: 6)

                    Text(entry.exerciseName)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)

                    if let n = entry.notes, !n.isEmpty {
                        Text("(\(n))")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }

                    Spacer()

                    Text(entry.formattedSummary)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .contextMenu {
                    Button(role: .destructive) {
                        store.deleteEntry(entryID: entry.id, fromWorkoutID: session.id)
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

    // MARK: - Actions

    private func addEmptyRow() {
        let newRow = SessionDraftRow()
        store.sessionDraftRows.append(newRow)
        focusedRowID = newRow.id
        store.triggerHaptic(.light)
    }

    private func removeRow(id: String) {
        store.sessionDraftRows.removeAll { $0.id == id }
        if store.sessionDraftRows.isEmpty {
            store.sessionDraftRows = [SessionDraftRow()]
        }
    }

    private func clearDraft() {
        store.sessionDraftRows = [SessionDraftRow()]
        store.sessionDraftText = ""
        expandedNoteRowIDs.removeAll()
    }

    private func loadSplitIntoDraft(_ prevSession: WorkoutSession) {
        if inputStyle == .rows {
            store.sessionDraftRows = prevSession.entries.map { e in
                SessionDraftRow(
                    exerciseInput: e.exerciseName,
                    weightText: e.weight > 0 ? NumberFormatters.clean(e.weight) : "",
                    setsText: NumberFormatters.clean(e.sets),
                    noteText: "",
                    isConfirmedName: true
                )
            }
        } else {
            store.sessionDraftText = prevSession.entries.map { e in
                let w = e.weight > 0 ? NumberFormatters.clean(e.weight) : "0"
                return "\(e.exerciseName) \(w) x \(NumberFormatters.clean(e.sets))"
            }.joined(separator: "\n")
        }
        store.triggerHaptic(.light)
    }

    private func switchInputStyle(to target: SessionInputStyle) {
        guard target != inputStyle else { return }
        if target == .text {
            // Convert non-empty structured rows into clean lines if draft text is empty
            let nonEmpty = store.sessionDraftRows.filter { !$0.exerciseInput.trimmingCharacters(in: .whitespaces).isEmpty }
            if !nonEmpty.isEmpty && store.sessionDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.sessionDraftText = nonEmpty.map { r in
                    var s = r.exerciseInput
                    if !r.weightText.isEmpty {
                        s += " \(r.weightText) x \(r.setsText.isEmpty ? "1" : r.setsText)"
                    }
                    if !r.noteText.isEmpty {
                        s += " (\(r.noteText))"
                    }
                    return s
                }.joined(separator: "\n")
            }
        } else {
            let parsed = textModeAnalyses
            if !parsed.isEmpty && store.sessionDraftRows.allSatisfy({ $0.exerciseInput.trimmingCharacters(in: .whitespaces).isEmpty }) {
                store.sessionDraftRows = parsed.map { item in
                    SessionDraftRow(
                        exerciseInput: item.rawTypedName,
                        weightText: item.parsedEntry.weight > 0 ? NumberFormatters.clean(item.parsedEntry.weight) : "",
                        setsText: NumberFormatters.clean(item.parsedEntry.sets),
                        noteText: item.parsedEntry.notes ?? "",
                        isConfirmedName: item.confidence == .exact
                    )
                }
            }
        }
        inputStyle = target
    }

    private func handleSaveTapped() {
        let items: [DraftLineAnalysis] = inputStyle == .rows
            ? nonEmptyRowAnalyses.map(\.analysis)
            : textModeAnalyses

        guard !items.isEmpty else { return }

        let needsReview = items.contains { $0.confidence.requiresConfirmation }
        if needsReview {
            pendingReviewBatch = ReviewBatchPayload(items: items)
        } else {
            commitFinalEntries(items.map(\.parsedEntry))
        }
    }

    private func commitFinalEntries(_ entries: [WorkoutEntry]) {
        guard !entries.isEmpty else { return }
        store.logBatchEntries(entries, on: sessionDate)
        clearDraft()
        savedBannerText = "Saved \(entries.count) \(entries.count == 1 ? "exercise" : "exercises") to \(DateFormatters.shortDisplay(from: sessionDate))."
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
            savedBannerText = nil
        }
    }
}

// MARK: - Individual Session Builder Row

struct SessionRowEditor: View {
    @Environment(WorkoutStore.self) private var store

    @Binding var row: SessionDraftRow
    let rowNumber: Int
    let isNameFocused: Bool
    let showNoteField: Bool
    let canRemove: Bool
    var onFocusChanged: (Bool) -> Void
    var onToggleNote: () -> Void
    var onSubmitExerciseField: () -> Void
    var onRemove: () -> Void

    @FocusState private var localNameFocus: Bool

    private var liveAnalysis: DraftLineAnalysis? {
        FuzzyExerciseMatcher.analyzeStructuredRow(
            row: row,
            rowNumber: rowNumber,
            catalog: store.exercises,
            snapshots: store.rowSnapshots,
            learnedAliases: store.learnedAliases
        )
    }

    private var suggestions: [ExerciseDefinition] {
        guard localNameFocus && !row.isConfirmedName else { return [] }
        return FuzzyExerciseMatcher.autocompleteSuggestions(
            for: row.exerciseInput,
            catalog: store.exercises,
            snapshots: store.rowSnapshots,
            limit: 3
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Main Row: Exercise | Weight | Sets | Remove
            HStack(spacing: 8) {
                TextField("Exercise name...", text: $row.exerciseInput)
                    .focused($localNameFocus)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .submitLabel(.next)
                    .onSubmit {
                        onSubmitExerciseField()
                    }
                    .onChange(of: row.exerciseInput) { _, newValue in
                        if !store.exercises.contains(where: { $0.name.caseInsensitiveCompare(newValue) == .orderedSame }) {
                            row.isConfirmedName = false
                        }
                    }
                    .frame(maxWidth: .infinity)

                TextField("0", text: $row.weightText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 62, height: 34)
                    .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))

                TextField("1", text: $row.setsText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 54, height: 34)
                    .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))

                if canRemove {
                    Button(action: onRemove) {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 22, height: 28)
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 22, height: 28)
                }
            }

            // Autocomplete Pills While Typing
            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(suggestions) { ex in
                            let snap = store.rowSnapshots[ex.name]
                            Button {
                                acceptSuggestion(ex)
                            } label: {
                                HStack(spacing: 4) {
                                    Text(ex.name)
                                        .font(.system(size: 11, weight: .semibold))
                                    if let last = snap?.latestEntry {
                                        Text(last.formattedSummary)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(Theme.muted)
                                    }
                                }
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else if let analysis = liveAnalysis {
                // Contextual Last Weight + Inline Autocorrect Hint + Note Toggle
                HStack(spacing: 8) {
                    if let target = analysis.topMatch {
                        if analysis.confidence.requiresConfirmation {
                            Button {
                                acceptSuggestion(target)
                            } label: {
                                Text("→ \(target.name)?")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 4))
                            }
                            .buttonStyle(.plain)
                        }

                        if let snap = store.rowSnapshots[target.name], let prev = snap.latestEntry {
                            let prevText = snap.latestShortDate.map { "Last (\($0)): \(prev.formattedSummary)" } ?? "Last: \(prev.formattedSummary)"
                            let noteSuffix = (prev.notes?.isEmpty == false) ? " · \(prev.notes!)" : ""
                            Text(prevText + noteSuffix)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                        }
                    } else {
                        Text("New activity (will ask on save)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.muted)
                    }

                    Spacer()

                    if !showNoteField {
                        Button("+ note") {
                            onToggleNote()
                        }
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.muted)
                        .buttonStyle(.plain)
                    }
                }
            }

            if showNoteField {
                HStack(spacing: 6) {
                    TextField("Note (e.g. try heavier, stay, form)...", text: $row.noteText)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.ink)
                    Button {
                        row.noteText = ""
                        onToggleNote()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.border, lineWidth: 1))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .onChange(of: localNameFocus) { _, focused in
            onFocusChanged(focused)
        }
        .onChange(of: isNameFocused) { _, shouldFocus in
            if shouldFocus && !localNameFocus {
                localNameFocus = true
            } else if !shouldFocus && localNameFocus {
                localNameFocus = false
            }
        }
    }

    private func acceptSuggestion(_ ex: ExerciseDefinition) {
        row.exerciseInput = ex.name
        row.isConfirmedName = true
        if row.weightText.trimmingCharacters(in: .whitespaces).isEmpty,
           let prev = store.rowSnapshots[ex.name]?.latestEntry {
            if prev.weight > 0 {
                row.weightText = NumberFormatters.clean(prev.weight)
            }
            row.setsText = NumberFormatters.clean(prev.sets)
        }
        localNameFocus = false
        store.triggerHaptic(.light)
    }
}

// MARK: - Smart Autocorrect & Confirmation Sheet

struct ReviewBatchPayload: Identifiable {
    let id = UUID().uuidString
    let items: [DraftLineAnalysis]
}

enum ItemResolutionChoice: Equatable {
    case existing(ExerciseDefinition)
    case createNew(name: String, category: MuscleCategory)
}

struct SessionAutocorrectSheet: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let payload: ReviewBatchPayload
    var onConfirm: (_ entries: [WorkoutEntry], _ aliasesToLearn: [(String, String)]) -> Void

    @State private var decisions: [String: ItemResolutionChoice] = [:]
    @State private var rememberShorthands: Bool = true
    @State private var browsingItemID: String?

    private var uncertainItems: [DraftLineAnalysis] {
        payload.items.filter { $0.confidence.requiresConfirmation }
    }

    private var exactCount: Int {
        payload.items.count - uncertainItems.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(headerSubtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 16)

                    ForEach(uncertainItems) { item in
                        resolutionCard(for: item)
                            .padding(.horizontal, 16)
                    }

                    HStack {
                        Text("Remember confirmed shorthands for next time")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Toggle("", isOn: $rememberShorthands)
                            .labelsHidden()
                            .tint(Theme.ink)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                }
                .padding(.vertical, 14)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Confirm Names")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save All") {
                        finalizeAndSave()
                    }
                    .fontWeight(.bold)
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { browsingItemID != nil },
                    set: { if !$0 { browsingItemID = nil } }
                )
            ) {
                FullExerciseSearchPickerSheet { picked in
                    if let id = browsingItemID {
                        decisions[id] = .existing(picked)
                    }
                    browsingItemID = nil
                }
            }
            .onAppear {
                initializeDefaultDecisions()
            }
        }
    }

    private var headerSubtitle: String {
        if exactCount > 0 {
            return "\(exactCount) \(exactCount == 1 ? "exercise" : "exercises") matched automatically. Confirm \(uncertainItems.count) below:"
        }
        return "Confirm how these \(uncertainItems.count) \(uncertainItems.count == 1 ? "entry" : "entries") should be logged:"
    }

    private func resolutionCard(for item: DraftLineAnalysis) -> some View {
        let currentChoice = decisions[item.id]
        let candidateList: [ExerciseDefinition] = {
            var arr: [ExerciseDefinition] = []
            if let top = item.topMatch { arr.append(top) }
            for alt in item.alternatives where !arr.contains(where: { $0.name == alt.name }) {
                arr.append(alt)
            }
            return Array(arr.prefix(4))
        }()

        let cleanNewTitle = prettyTitle(item.rawTypedName)

        return VStack(alignment: .leading, spacing: 10) {
            // Typed Input Summary
            HStack {
                Text("\"\(item.rawTypedName)\"")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(item.parsedEntry.formattedSummary)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.ink)
            }

            if let reason = item.reasonNote {
                Text(reason)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }

            Rectangle().fill(Theme.border).frame(height: 1)

            // Existing Candidate Buttons
            VStack(spacing: 6) {
                ForEach(candidateList) { cand in
                    let isSelected = (currentChoice == .existing(cand))
                    let snap = store.rowSnapshots[cand.name]

                    Button {
                        decisions[item.id] = .existing(cand)
                        store.triggerHaptic(.light)
                    } label: {
                        HStack {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(isSelected ? Theme.ink : Theme.muted)

                            Text(cand.name)
                                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(Theme.ink)

                            Spacer()

                            if let last = snap?.latestEntry {
                                Text("Last \(last.formattedSummary)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            isSelected ? Theme.subtleFill : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                    }
                    .buttonStyle(.plain)
                }

                // Create as Brand-New Exercise Option
                let isCreatingNew: Bool = {
                    if case .createNew = currentChoice { return true }
                    return false
                }()

                Button {
                    let defaultCat = MuscleCategory(fromString: item.parsedEntry.category)
                    decisions[item.id] = .createNew(name: cleanNewTitle, category: defaultCat == .other ? .chest : defaultCat)
                    store.triggerHaptic(.light)
                } label: {
                    HStack {
                        Image(systemName: isCreatingNew ? "checkmark.circle.fill" : "plus.circle")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(isCreatingNew ? Theme.ink : Theme.muted)

                        Text("Create new activity \"\(cleanNewTitle)\"")
                            .font(.system(size: 13, weight: isCreatingNew ? .semibold : .regular))
                            .foregroundStyle(Theme.ink)

                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        isCreatingNew ? Theme.subtleFill : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                }
                .buttonStyle(.plain)

                if case .createNew(let newName, let chosenCat) = currentChoice {
                    HStack {
                        Text("Category")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        Picker("Category", selection: Binding(
                            get: { chosenCat },
                            set: { decisions[item.id] = .createNew(name: newName, category: $0) }
                        )) {
                            ForEach(MuscleCategory.allCases.filter { $0 != .other }) { c in
                                Text(c.rawValue).tag(c)
                            }
                        }
                        .tint(Theme.ink)
                    }
                    .padding(.horizontal, 10)
                }

                // Browse full catalog fallback
                HStack {
                    Button("Pick another existing activity...") {
                        browsingItemID = item.id
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.top, 2)
            }
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border, lineWidth: 1))
    }

    private func initializeDefaultDecisions() {
        for item in uncertainItems {
            if let top = item.topMatch {
                decisions[item.id] = .existing(top)
            } else {
                let defaultCat = MuscleCategory(fromString: item.parsedEntry.category)
                decisions[item.id] = .createNew(
                    name: prettyTitle(item.rawTypedName),
                    category: defaultCat == .other ? .chest : defaultCat
                )
            }
        }
    }

    private func finalizeAndSave() {
        var finalEntries: [WorkoutEntry] = []
        var aliases: [(String, String)] = []

        for item in payload.items {
            var entry = item.parsedEntry
            if item.confidence.requiresConfirmation, let choice = decisions[item.id] {
                switch choice {
                case .existing(let def):
                    entry.exerciseName = def.name
                    entry.category = def.category
                    entry.equipment = def.equipment
                    entry.isCardio = def.isCardio
                    if rememberShorthands {
                        aliases.append((item.rawTypedName, def.name))
                    }
                case .createNew(let name, let cat):
                    let created = store.addCustomExercise(name: name, category: cat, equipment: entry.equipment)
                    entry.exerciseName = created.name
                    entry.category = created.category
                    entry.equipment = created.equipment
                    entry.isCardio = created.isCardio
                }
            }
            finalEntries.append(entry)
        }

        dismiss()
        onConfirm(finalEntries, aliases)
    }

    private func prettyTitle(_ s: String) -> String {
        s.split(separator: " ").map { w in
            w.prefix(1).uppercased() + w.dropFirst().lowercased()
        }.joined(separator: " ")
    }
}

struct FullExerciseSearchPickerSheet: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var onPick: (ExerciseDefinition) -> Void
    @State private var search = ""

    private var filtered: [ExerciseDefinition] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = q.isEmpty
            ? store.exercises
            : store.exercises.filter { $0.name.lowercased().contains(q) || $0.category.lowercased().contains(q) }
        return store.sortedExercises(base, mode: .frequent)
    }

    var body: some View {
        NavigationStack {
            List(filtered) { ex in
                Button {
                    onPick(ex)
                    dismiss()
                } label: {
                    HStack {
                        Text(ex.name)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(ex.category)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .searchable(text: $search, prompt: "Search all exercises...")
            .navigationTitle("Pick Activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
