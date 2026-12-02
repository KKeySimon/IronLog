import Foundation
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct ExerciseHistoryPoint: Identifiable, Hashable {
    var id: String
    var workoutID: String
    var entryID: String
    var date: Date
    var isoDate: String
    var weight: Double
    var sets: Double
    var reps: Int?
    var durationMinutes: Double?
    var workload: Double
    var notes: String?
}

struct ExerciseSummaryStats {
    var exercise: ExerciseDefinition
    var displayUnit: WeightUnit
    var sessionCount: Int
    var firstPoint: ExerciseHistoryPoint?
    var latestPoint: ExerciseHistoryPoint?
    var bestWeightPoint: ExerciseHistoryPoint?
    var bestWorkloadPoint: ExerciseHistoryPoint?
    var points: [ExerciseHistoryPoint]

    var weightGain: Double {
        guard let first = firstPoint?.weight, let best = bestWeightPoint?.weight, first > 0 else { return 0 }
        return best - first
    }
}

@Observable
final class WorkoutStore {
    var workouts: [WorkoutSession] = []
    var exercises: [ExerciseDefinition] = []
    var activeWorkoutID: String?
    var pinnedExercises: [String] = []
    var customExerciseOrder: [String] = []
    var learnedAliases: [String: String] = [:]
    var rowSnapshots: [String: ExerciseRowSnapshot] = [:]

    var sessionDraftText: String = UserDefaults.standard.string(forKey: "ironlog.sessionDraftText") ?? "" {
        didSet {
            UserDefaults.standard.set(sessionDraftText, forKey: "ironlog.sessionDraftText")
        }
    }

    var sessionDraftRows: [SessionDraftRow] = {
        if let data = UserDefaults.standard.data(forKey: "ironlog.sessionDraftRows"),
           let decoded = try? JSONDecoder().decode([SessionDraftRow].self, from: data),
           !decoded.isEmpty {
            return decoded
        }
        return [SessionDraftRow()]
    }() {
        didSet {
            if let data = try? JSONEncoder().encode(sessionDraftRows) {
                UserDefaults.standard.set(data, forKey: "ironlog.sessionDraftRows")
            }
        }
    }

    var sortModeRaw: String = UserDefaults.standard.string(forKey: "ironlog.exerciseSortMode") ?? ExerciseSortMode.recent.rawValue {
        didSet {
            UserDefaults.standard.set(sortModeRaw, forKey: "ironlog.exerciseSortMode")
        }
    }

    var sortMode: ExerciseSortMode {
        get { ExerciseSortMode(rawValue: sortModeRaw) ?? .recent }
        set { sortModeRaw = newValue.rawValue }
    }

    var appearanceRaw: String = UserDefaults.standard.string(forKey: "ironlog.appearance") ?? AppearancePreference.light.rawValue {
        didSet {
            UserDefaults.standard.set(appearanceRaw, forKey: "ironlog.appearance")
        }
    }

    var appearance: AppearancePreference {
        get { AppearancePreference(rawValue: appearanceRaw) ?? .light }
        set { appearanceRaw = newValue.rawValue }
    }

    var defaultUnitRaw: String = UserDefaults.standard.string(forKey: "ironlog.defaultUnit") ?? WeightUnit.lb.rawValue {
        didSet {
            UserDefaults.standard.set(defaultUnitRaw, forKey: "ironlog.defaultUnit")
        }
    }

    var defaultUnit: WeightUnit {
        get { WeightUnit(rawValue: defaultUnitRaw) ?? .lb }
        set { defaultUnitRaw = newValue.rawValue }
    }

    // Rest timer state
    var restSecondsRemaining: Int = 0
    var restTotalSeconds: Int = 0
    private var restTimer: Timer?

    private let storageURL: URL

    init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("IronLog", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.storageURL = dir.appendingPathComponent("workouts_state_v1.json")

        loadOrSeed()
    }

    // MARK: - Persistence & Indexing

    private static let bodyweightZeroAllowed: Set<String> = [
        "Pull-Ups", "Push-Ups", "Dips", "Plank", "Pistol Squat",
        "Hanging / Ab Leg Raises", "Sit-Ups", "Russian Twists", "Back Extension"
    ]

    func loadOrSeed() {
        let fm = FileManager.default
        if fm.fileExists(atPath: storageURL.path),
           let data = try? Data(contentsOf: storageURL),
           let decoded = try? JSONDecoder().decode(PersistedAppState.self, from: data) {
            self.workouts = decoded.workouts
            self.exercises = decoded.exercises
            self.activeWorkoutID = decoded.activeWorkoutID
            self.pinnedExercises = decoded.pinnedExercises ?? []
            self.customExerciseOrder = decoded.customExerciseOrder ?? []
            self.learnedAliases = decoded.learnedAliases ?? [:]

            if decoded.schemaVersion < 3 {
                // Upgrade historical seed workouts (<= 2026-11-17) to cleaned & unit-tagged v3 seed while keeping any user workouts logged after 2026-11-17
                if let seedURL = Bundle.main.url(forResource: "seed_workouts", withExtension: "json"),
                   let seedData = try? Data(contentsOf: seedURL),
                   let seed = try? JSONDecoder().decode(SeedDatabase.self, from: seedData) {
                    let postSeedWorkouts = self.workouts.filter { $0.date > "2026-11-17" }
                    self.workouts = postSeedWorkouts + seed.workouts
                    for ex in seed.exercises where !self.exercises.contains(where: { $0.name.caseInsensitiveCompare(ex.name) == .orderedSame }) {
                        self.exercises.append(ex)
                    }
                }
                _ = removeObviousOutliers(saveAfter: false)
                sortAndReindex()
                save()
            } else {
                sortAndReindex()
            }
            return
        }

        if let seedURL = Bundle.main.url(forResource: "seed_workouts", withExtension: "json"),
           let data = try? Data(contentsOf: seedURL),
           let seed = try? JSONDecoder().decode(SeedDatabase.self, from: data) {
            self.workouts = seed.workouts
            self.exercises = seed.exercises
            self.activeWorkoutID = nil
            self.pinnedExercises = []
            self.customExerciseOrder = []
            sortAndReindex()
            save()
        }
    }

    func save() {
        let state = PersistedAppState(
            schemaVersion: 3,
            activeWorkoutID: activeWorkoutID,
            exercises: exercises,
            workouts: workouts,
            pinnedExercises: pinnedExercises,
            customExerciseOrder: customExerciseOrder,
            learnedAliases: learnedAliases
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(state) {
            try? data.write(to: storageURL, options: [.atomic])
        }
    }

    func learnAlias(rawTypedName: String, targetExerciseName: String) {
        let key = FuzzyExerciseMatcher.normalizeKey(rawTypedName)
        guard !key.isEmpty, key.lowercased() != targetExerciseName.lowercased() else { return }
        learnedAliases[key] = targetExerciseName
        save()
    }

    @discardableResult
    func logBatchEntries(_ entries: [WorkoutEntry], on date: Date = Date()) -> WorkoutSession? {
        guard !entries.isEmpty else { return nil }
        let iso = DateFormatters.isoString(from: date)
        for e in entries {
            ensureExerciseExists(from: e)
        }

        if let idx = workouts.firstIndex(where: { $0.date == iso }) {
            workouts[idx].entries.append(contentsOf: entries)
            workouts[idx].title = WorkoutSession.inferTitle(from: workouts[idx].entries)
        } else {
            let session = WorkoutSession(
                date: iso,
                isEstimatedDate: false,
                title: WorkoutSession.inferTitle(from: entries),
                entries: entries
            )
            workouts.insert(session, at: 0)
        }

        sortAndReindex()
        triggerSuccessHaptic()
        save()
        return workouts.first(where: { $0.date == iso })
    }

    @discardableResult
    func removeObviousOutliers(saveAfter: Bool = true) -> Int {
        var removedCount = 0

        // 1. Remove unrecorded 0-weight placeholders on strictly weighted equipment
        for wIdx in workouts.indices {
            guard workouts[wIdx].entries.count > 1 else { continue }
            let before = workouts[wIdx].entries.count
            workouts[wIdx].entries.removeAll { e in
                !e.isCardio && e.weight <= 0 && !Self.bodyweightZeroAllowed.contains(e.exerciseName)
            }
            removedCount += (before - workouts[wIdx].entries.count)
        }

        // 2. Two-pass local-window spike & cliff scrubber (chronological oldest -> newest)
        let assistedLifts: Set<String> = ["Assisted Pull-Ups", "Assisted Dips"]

        for _ in 0..<2 {
            var chronByExercise: [String: [WorkoutEntry]] = [:]
            for session in workouts.reversed() {
                for entry in session.entries where !entry.isCardio && entry.weight > 0 {
                    chronByExercise[entry.exerciseName, default: []].append(entry)
                }
            }

            var outlierEntryIDs = Set<String>()
            for (name, items) in chronByExercise {
                let n = items.count
                guard n >= 4 else { continue }
                let weights = items.map { $0.weight(in: .lb) }
                let globalMed = Self.median(of: weights)

                for i in 0..<n {
                    if let raw = items[i].rawText, QuickLineParser.detectExplicitUnit(in: raw) != nil {
                        continue
                    }
                    let wt = weights[i]
                    let lo = max(0, i - 3)
                    let hi = min(n - 1, i + 3)
                    var neighbors: [Double] = []
                    for j in lo...hi where j != i {
                        neighbors.append(weights[j])
                    }
                    guard neighbors.count >= 2 else { continue }
                    let localMed = Self.median(of: neighbors)

                    var adj: [Double] = []
                    if i > 0 { adj.append(weights[i - 1]) }
                    if i + 1 < n { adj.append(weights[i + 1]) }
                    guard let maxAdj = adj.max(), let minAdj = adj.min() else { continue }

                    let similarOrHigherCount = weights.filter { $0 >= wt * 0.95 }.count
                    let isSpike: Bool
                    if similarOrHigherCount >= 3 {
                        isSpike = false
                    } else {
                        isSpike = (wt > localMed * 1.60 && wt > maxAdj * 1.38)
                            || (wt > globalMed * 2.5 && wt > maxAdj * 1.35)
                    }

                    let isCliff: Bool
                    if i == 0 || (assistedLifts.contains(name) && i >= n - 2) {
                        isCliff = false
                    } else {
                        isCliff = wt < localMed * 0.50 && wt < minAdj * 0.68
                    }

                    if isSpike || isCliff {
                        outlierEntryIDs.insert(items[i].id)
                    }
                }
            }

            if outlierEntryIDs.isEmpty { break }
            for wIdx in workouts.indices {
                let before = workouts[wIdx].entries.count
                workouts[wIdx].entries.removeAll { outlierEntryIDs.contains($0.id) }
                removedCount += (before - workouts[wIdx].entries.count)
            }
            workouts.removeAll { $0.entries.isEmpty }
        }

        if saveAfter {
            sortAndReindex()
            save()
        }
        return removedCount
    }

    private static func median(of values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[mid - 1] + sorted[mid]) / 2.0
        }
        return sorted[mid]
    }

    private func sortAndReindex() {
        workouts.sort { a, b in
            if a.date != b.date {
                return a.date > b.date
            }
            return a.id > b.id
        }
        exercises.sort { a, b in
            if a.category != b.category {
                return a.category < b.category
            }
            return a.name < b.name
        }
        rebuildRowSnapshots()
        ensureCustomOrderComplete()
    }

    private func rebuildRowSnapshots() {
        let todayISO = DateFormatters.isoString(from: Date())
        var latestByName: [String: (WorkoutSession, WorkoutEntry)] = [:]
        var todayByName: [String: WorkoutEntry] = [:]
        var sparkByName: [String: [Double]] = [:]
        var countByName: [String: Int] = [:]
        var scoreByName: [String: Int] = [:]
        var maxWeightByName: [String: Double] = [:]

        // Iterate oldest -> newest for chronological sparklines
        let total = workouts.count
        for (revIdx, session) in workouts.reversed().enumerated() {
            let fromNewestIdx = total - 1 - revIdx
            let recencyBonus = fromNewestIdx < 12 ? 12 : (fromNewestIdx < 40 ? 4 : 1)

            for entry in session.entries {
                let name = entry.exerciseName
                latestByName[name] = (session, entry)
                if session.date == todayISO {
                    todayByName[name] = entry
                }
                let val = entry.isCardio ? (entry.durationMinutes ?? entry.weight) : entry.weight(in: .lb)
                if val > 0 {
                    sparkByName[name, default: []].append(val)
                }
                let wtLb = entry.weight(in: .lb)
                if !entry.isCardio && wtLb > (maxWeightByName[name] ?? 0) {
                    maxWeightByName[name] = wtLb
                }
                countByName[name, default: 0] += 1
                scoreByName[name, default: 0] += recencyBonus
            }
        }

        var built: [String: ExerciseRowSnapshot] = [:]
        for ex in exercises {
            let latest = latestByName[ex.name]
            let spark = Array((sparkByName[ex.name] ?? []).suffix(12))
            built[ex.name] = ExerciseRowSnapshot(
                latestSessionDate: latest?.0.date,
                latestShortDate: latest?.0.shortDisplayDate,
                latestEntry: latest?.1,
                loggedTodayEntry: todayByName[ex.name],
                recentSparkline: spark,
                totalSessions: countByName[ex.name] ?? 0,
                recencyScore: scoreByName[ex.name] ?? 0,
                maxWeight: maxWeightByName[ex.name] ?? 0
            )
        }
        self.rowSnapshots = built
    }

    // MARK: - Exercise Sorting, Pinning & Custom Order

    func isPinned(_ exerciseName: String) -> Bool {
        pinnedExercises.contains(exerciseName)
    }

    func togglePin(for exerciseName: String) {
        if let idx = pinnedExercises.firstIndex(of: exerciseName) {
            pinnedExercises.remove(at: idx)
        } else {
            pinnedExercises.append(exerciseName)
        }
        triggerHaptic(.light)
        save()
    }

    private func ensureCustomOrderComplete() {
        let validNames = Set(exercises.map(\.name))
        customExerciseOrder.removeAll { !validNames.contains($0) }
        let existing = Set(customExerciseOrder)
        let missing = exercises
            .filter { !existing.contains($0.name) }
            .sorted { (rowSnapshots[$0.name]?.recencyScore ?? 0) > (rowSnapshots[$1.name]?.recencyScore ?? 0) }
            .map(\.name)
        customExerciseOrder.append(contentsOf: missing)
    }

    func moveCustomOrder(fromOffsets: IndexSet, toOffset: Int) {
        ensureCustomOrderComplete()
        customExerciseOrder.move(fromOffsets: fromOffsets, toOffset: toOffset)
        sortMode = .custom
        save()
    }

    func sortedExercises(_ list: [ExerciseDefinition], mode: ExerciseSortMode? = nil) -> [ExerciseDefinition] {
        let activeMode = mode ?? sortMode
        let pinnedIndex = Dictionary(uniqueKeysWithValues: pinnedExercises.enumerated().map { ($1, $0) })
        let customIndex = Dictionary(uniqueKeysWithValues: customExerciseOrder.enumerated().map { ($1, $0) })

        return list.sorted { a, b in
            let pa = pinnedIndex[a.name]
            let pb = pinnedIndex[b.name]
            if let pa, let pb { return pa < pb }
            if pa != nil { return true }
            if pb != nil { return false }

            let sa = rowSnapshots[a.name]
            let sb = rowSnapshots[b.name]

            switch activeMode {
            case .recent:
                let da = sa?.latestSessionDate ?? ""
                let db = sb?.latestSessionDate ?? ""
                if da != db { return da > db }
                let ra = sa?.recencyScore ?? 0
                let rb = sb?.recencyScore ?? 0
                if ra != rb { return ra > rb }
                return a.name < b.name

            case .frequent:
                let ca = sa?.totalSessions ?? 0
                let cb = sb?.totalSessions ?? 0
                if ca != cb { return ca > cb }
                return a.name < b.name

            case .muscleGroup:
                let oa = MuscleCategory.allCases.firstIndex(of: a.muscleCategory) ?? 99
                let ob = MuscleCategory.allCases.firstIndex(of: b.muscleCategory) ?? 99
                if oa != ob { return oa < ob }
                let ca = sa?.totalSessions ?? 0
                let cb = sb?.totalSessions ?? 0
                if ca != cb { return ca > cb }
                return a.name < b.name

            case .alphabetical:
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending

            case .heaviest:
                let wa = sa?.maxWeight ?? 0
                let wb = sb?.maxWeight ?? 0
                if wa != wb { return wa > wb }
                return a.name < b.name

            case .custom:
                let ia = customIndex[a.name] ?? Int.max
                let ib = customIndex[b.name] ?? Int.max
                if ia != ib { return ia < ib }
                return a.name < b.name
            }
        }
    }

    /// Deletes an exercise/activity from the library and removes all of its logged entries across sessions.
    func deleteExercise(named name: String) {
        exercises.removeAll { $0.name == name }
        pinnedExercises.removeAll { $0 == name }
        customExerciseOrder.removeAll { $0 == name }

        for idx in workouts.indices {
            workouts[idx].entries.removeAll { $0.exerciseName == name }
        }
        workouts.removeAll { $0.entries.isEmpty }

        sortAndReindex()
        triggerHaptic(.medium)
        save()
    }

    // MARK: - Setgraph Exercise-First Logging

    var todayWorkout: WorkoutSession? {
        let todayISO = DateFormatters.isoString(from: Date())
        return workouts.first(where: { $0.date == todayISO })
    }

    var todayLoggedCount: Int {
        todayWorkout?.entries.count ?? 0
    }

    /// Logs an entry directly onto the given date's workout (creating today's session automatically if needed).
    @discardableResult
    func logExerciseEntry(_ entry: WorkoutEntry, on date: Date = Date()) -> WorkoutSession {
        let iso = DateFormatters.isoString(from: date)
        ensureExerciseExists(from: entry)

        if let idx = workouts.firstIndex(where: { $0.date == iso }) {
            workouts[idx].entries.append(entry)
            workouts[idx].title = WorkoutSession.inferTitle(from: workouts[idx].entries)
            sortAndReindex()
            triggerHaptic(.medium)
            save()
            return workouts.first(where: { $0.date == iso })!
        } else {
            let session = WorkoutSession(
                date: iso,
                isEstimatedDate: false,
                title: WorkoutSession.inferTitle(from: [entry]),
                entries: [entry]
            )
            workouts.insert(session, at: 0)
            sortAndReindex()
            triggerHaptic(.medium)
            save()
            return session
        }
    }

    // MARK: - Session & Entry Editing

    @discardableResult
    func createOrOpenSession(on date: Date) -> WorkoutSession {
        let iso = DateFormatters.isoString(from: date)
        if let existing = workouts.first(where: { $0.date == iso }) {
            return existing
        }
        let session = WorkoutSession(date: iso, isEstimatedDate: false, title: "Workout", entries: [])
        workouts.insert(session, at: 0)
        sortAndReindex()
        save()
        return session
    }

    func addEntry(_ entry: WorkoutEntry, toWorkoutID workoutID: String) {
        guard let idx = workouts.firstIndex(where: { $0.id == workoutID }) else { return }
        workouts[idx].entries.append(entry)
        workouts[idx].refreshAutoTitleIfDefault()
        ensureExerciseExists(from: entry)
        sortAndReindex()
        triggerHaptic(.light)
        save()
    }

    func updateEntry(_ entry: WorkoutEntry, inWorkoutID workoutID: String) {
        guard let wIdx = workouts.firstIndex(where: { $0.id == workoutID }),
              let eIdx = workouts[wIdx].entries.firstIndex(where: { $0.id == entry.id }) else { return }
        workouts[wIdx].entries[eIdx] = entry
        workouts[wIdx].refreshAutoTitleIfDefault()
        ensureExerciseExists(from: entry)
        sortAndReindex()
        save()
    }

    func deleteEntry(entryID: String, fromWorkoutID workoutID: String) {
        guard let wIdx = workouts.firstIndex(where: { $0.id == workoutID }) else { return }
        workouts[wIdx].entries.removeAll { $0.id == entryID }
        if workouts[wIdx].entries.isEmpty {
            workouts.remove(at: wIdx)
        }
        sortAndReindex()
        save()
    }

    func updateWorkoutMeta(workoutID: String, title: String, isoDate: String, notes: String?) {
        guard let idx = workouts.firstIndex(where: { $0.id == workoutID }) else { return }
        workouts[idx].title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Workout" : title
        workouts[idx].date = isoDate
        workouts[idx].isEstimatedDate = false
        let cleanNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        workouts[idx].notes = (cleanNotes?.isEmpty == false) ? cleanNotes : nil
        sortAndReindex()
        save()
    }

    func deleteWorkout(id: String) {
        workouts.removeAll { $0.id == id }
        sortAndReindex()
        save()
    }

    func addCustomExercise(name: String, category: MuscleCategory, equipment: String) -> ExerciseDefinition {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = exercises.first(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
            return existing
        }
        let def = ExerciseDefinition(
            name: clean,
            category: category.rawValue,
            equipment: equipment.isEmpty ? "Free Weight" : equipment,
            isCardio: category == .cardio
        )
        exercises.append(def)
        sortAndReindex()
        save()
        return def
    }

    private func ensureExerciseExists(from entry: WorkoutEntry) {
        if !exercises.contains(where: { $0.name.caseInsensitiveCompare(entry.exerciseName) == .orderedSame }) {
            exercises.append(
                ExerciseDefinition(
                    name: entry.exerciseName,
                    category: entry.category,
                    equipment: entry.equipment,
                    isCardio: entry.isCardio
                )
            )
        }
    }

    // MARK: - Queries & Analytics

    func lastPerformance(for exerciseName: String, excludingWorkoutID: String? = nil) -> (session: WorkoutSession, entry: WorkoutEntry)? {
        for session in workouts where session.id != excludingWorkoutID {
            if let entry = session.entries.last(where: { $0.exerciseName == exerciseName }) {
                return (session, entry)
            }
        }
        return nil
    }

    func logCount(for exerciseName: String) -> Int {
        rowSnapshots[exerciseName]?.totalSessions ?? 0
    }

    /// Returns every individual logged entry for an exercise in newest-first order (for the ledger)
    func ledgerEntries(for exerciseName: String) -> [(session: WorkoutSession, entry: WorkoutEntry)] {
        var rows: [(WorkoutSession, WorkoutEntry)] = []
        for session in workouts {
            for entry in session.entries.reversed() where entry.exerciseName == exerciseName {
                rows.append((session, entry))
            }
        }
        return rows
    }

    func preferredUnit(for exerciseName: String) -> WeightUnit {
        rowSnapshots[exerciseName]?.latestEntry?.unit ?? defaultUnit
    }

    func exerciseStats(for exerciseName: String, in targetUnit: WeightUnit? = nil) -> ExerciseSummaryStats {
        let def = exercises.first(where: { $0.name == exerciseName })
            ?? ExerciseDefinition(name: exerciseName, category: "Other", equipment: "Free Weight", isCardio: false)
        let displayUnit = targetUnit ?? preferredUnit(for: exerciseName)

        let allowZero = def.isCardio || Self.bodyweightZeroAllowed.contains(exerciseName)
        var points: [ExerciseHistoryPoint] = []
        for session in workouts.reversed() {
            let matching = session.entries.filter {
                $0.exerciseName == exerciseName && (allowZero || $0.weight > 0)
            }
            guard !matching.isEmpty else { continue }
            if let bestForDay = matching.max(by: { ($0.weight(in: displayUnit), $0.sets) < ($1.weight(in: displayUnit), $1.sets) }) {
                let bestNormalized = (bestForDay.weight(in: displayUnit) * 10).rounded() / 10
                let totalSetsAtTopWeight = matching
                    .filter { abs($0.weight(in: displayUnit) - bestForDay.weight(in: displayUnit)) < 0.2 }
                    .reduce(0.0) { $0 + $1.sets }
                let combinedNotes = matching.compactMap(\.notes).joined(separator: "; ")
                points.append(
                    ExerciseHistoryPoint(
                        id: "\(session.id)-\(bestForDay.id)",
                        workoutID: session.id,
                        entryID: bestForDay.id,
                        date: session.parsedDate,
                        isoDate: session.date,
                        weight: bestNormalized,
                        sets: totalSetsAtTopWeight > 0 ? totalSetsAtTopWeight : bestForDay.sets,
                        reps: bestForDay.reps,
                        durationMinutes: bestForDay.durationMinutes,
                        workload: max(bestNormalized, 1.0) * max(totalSetsAtTopWeight, 0.25),
                        notes: combinedNotes.isEmpty ? nil : combinedNotes
                    )
                )
            }
        }

        let bestWeight = points.max { a, b in
            if a.weight != b.weight { return a.weight < b.weight }
            return a.sets < b.sets
        }
        let bestWorkload = points.max { $0.workload < $1.workload }

        return ExerciseSummaryStats(
            exercise: def,
            displayUnit: displayUnit,
            sessionCount: points.count,
            firstPoint: points.first,
            latestPoint: points.last,
            bestWeightPoint: bestWeight,
            bestWorkloadPoint: bestWorkload,
            points: points
        )
    }

    var totalLoggedSets: Double {
        workouts.reduce(0) { $0 + $1.totalSets }
    }

    // MARK: - Rest Timer

    func startRestTimer(seconds: Int) {
        restTimer?.invalidate()
        restTotalSeconds = seconds
        restSecondsRemaining = seconds
        triggerHaptic(.light)

        restTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            if self.restSecondsRemaining > 1 {
                self.restSecondsRemaining -= 1
            } else {
                self.restSecondsRemaining = 0
                self.restTotalSeconds = 0
                timer.invalidate()
                self.triggerSuccessHaptic()
            }
        }
    }

    func stopRestTimer() {
        restTimer?.invalidate()
        restTimer = nil
        restSecondsRemaining = 0
        restTotalSeconds = 0
    }

    // MARK: - Backup, Export & Import

    func exportJSONData() -> Data? {
        let state = PersistedAppState(
            schemaVersion: 3,
            activeWorkoutID: activeWorkoutID,
            exercises: exercises,
            workouts: workouts,
            pinnedExercises: pinnedExercises,
            customExerciseOrder: customExerciseOrder,
            learnedAliases: learnedAliases
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(state)
    }

    func exportCSVString() -> String {
        var rows = ["Date,Workout Title,Exercise,Category,Equipment,Weight,Unit,Sets,Reps,DurationMinutes,Notes"]
        for w in workouts.reversed() {
            for e in w.entries {
                let fields: [String] = [
                    w.date,
                    csvEscape(w.title),
                    csvEscape(e.exerciseName),
                    csvEscape(e.category),
                    csvEscape(e.equipment),
                    NumberFormatters.clean(e.weight),
                    e.isCardio ? "" : e.unit.rawValue,
                    NumberFormatters.clean(e.sets),
                    e.reps.map(String.init) ?? "",
                    e.durationMinutes.map { NumberFormatters.clean($0) } ?? "",
                    csvEscape(e.notes ?? "")
                ]
                rows.append(fields.joined(separator: ","))
            }
        }
        return rows.joined(separator: "\n")
    }

    @discardableResult
    func importJSONBackup(data: Data, replaceExisting: Bool) throws -> Int {
        let decoder = JSONDecoder()
        if let state = try? decoder.decode(PersistedAppState.self, from: data) {
            return applyImported(workouts: state.workouts, exercises: state.exercises, replace: replaceExisting)
        }
        let seed = try decoder.decode(SeedDatabase.self, from: data)
        return applyImported(workouts: seed.workouts, exercises: seed.exercises, replace: replaceExisting)
    }

    private func applyImported(workouts importedWorkouts: [WorkoutSession], exercises importedExercises: [ExerciseDefinition], replace: Bool) -> Int {
        if replace {
            self.workouts = importedWorkouts
            self.exercises = importedExercises
            self.activeWorkoutID = nil
            sortAndReindex()
            save()
            return importedWorkouts.count
        }

        var existingIDs = Set(workouts.map(\.id))
        var added = 0
        for w in importedWorkouts where !existingIDs.contains(w.id) {
            workouts.append(w)
            existingIDs.insert(w.id)
            added += 1
        }
        for ex in importedExercises where !exercises.contains(where: { $0.name.caseInsensitiveCompare(ex.name) == .orderedSame }) {
            exercises.append(ex)
        }
        sortAndReindex()
        save()
        return added
    }

    func resetToBundledSeed() {
        guard let seedURL = Bundle.main.url(forResource: "seed_workouts", withExtension: "json"),
              let data = try? Data(contentsOf: seedURL),
              let seed = try? JSONDecoder().decode(SeedDatabase.self, from: data) else { return }
        self.workouts = seed.workouts
        self.exercises = seed.exercises
        self.activeWorkoutID = nil
        sortAndReindex()
        save()
    }

    private func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }

    // MARK: - Haptics

    enum HapticStrength {
        case light, medium
    }

    func triggerHaptic(_ strength: HapticStrength) {
        #if canImport(UIKit)
        let generator = UIImpactFeedbackGenerator(style: strength == .light ? .light : .medium)
        generator.impactOccurred()
        #endif
    }

    func triggerSuccessHaptic() {
        #if canImport(UIKit)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif
    }
}
