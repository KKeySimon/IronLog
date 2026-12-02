import Foundation
import SwiftUI

enum MuscleCategory: String, Codable, CaseIterable, Identifiable {
    case chest = "Chest"
    case shoulders = "Shoulders"
    case back = "Back"
    case biceps = "Biceps"
    case triceps = "Triceps"
    case legs = "Legs"
    case core = "Core"
    case cardio = "Cardio"
    case other = "Other"

    var id: String { rawValue }

    init(fromString raw: String) {
        self = MuscleCategory.allCases.first { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame } ?? .other
    }

    var icon: String {
        switch self {
        case .chest: return "dumbbell.fill"
        case .shoulders: return "figure.strengthtraining.traditional"
        case .back: return "figure.rower"
        case .biceps: return "flame.fill"
        case .triceps: return "bolt.fill"
        case .legs: return "figure.Squat" == "figure.Squat" ? "figure.strengthtraining.functional" : "figure.walk"
        case .core: return "circle.grid.cross.fill"
        case .cardio: return "figure.run"
        case .other: return "sparkles"
        }
    }

    var tint: Color {
        switch self {
        case .chest: return Color(red: 0.98, green: 0.38, blue: 0.28)
        case .shoulders: return Color(red: 0.98, green: 0.62, blue: 0.16)
        case .back: return Color(red: 0.22, green: 0.62, blue: 0.98)
        case .biceps: return Color(red: 0.64, green: 0.42, blue: 0.98)
        case .triceps: return Color(red: 0.92, green: 0.34, blue: 0.68)
        case .legs: return Color(red: 0.18, green: 0.80, blue: 0.54)
        case .core: return Color(red: 0.20, green: 0.78, blue: 0.82)
        case .cardio: return Color(red: 0.96, green: 0.80, blue: 0.20)
        case .other: return .secondary
        }
    }
}

struct ExerciseDefinition: Codable, Identifiable, Hashable {
    var id: String { name }
    var name: String
    var category: String
    var equipment: String
    var isCardio: Bool

    var muscleCategory: MuscleCategory {
        MuscleCategory(fromString: category)
    }
}

enum WeightUnit: String, Codable, CaseIterable, Identifiable {
    case lb = "lb"
    case kg = "kg"

    var id: String { rawValue }
    static let kgToLb: Double = 2.20462262

    var label: String { rawValue }
    var upperLabel: String { rawValue.uppercased() }

    func convert(_ value: Double, to target: WeightUnit) -> Double {
        if self == target || value == 0 { return value }
        switch (self, target) {
        case (.kg, .lb):
            return value * Self.kgToLb
        case (.lb, .kg):
            return value / Self.kgToLb
        default:
            return value
        }
    }

    mutating func toggle() {
        self = (self == .lb) ? .kg : .lb
    }
}

struct WorkoutEntry: Codable, Identifiable, Hashable {
    var id: String
    var exerciseName: String
    var category: String
    var equipment: String
    var isCardio: Bool
    var weight: Double
    var unit: WeightUnit
    var sets: Double
    var reps: Int?
    var durationMinutes: Double?
    var notes: String?
    var rawText: String?

    enum CodingKeys: String, CodingKey {
        case id, exerciseName, category, equipment, isCardio, weight, unit, sets, reps, durationMinutes, notes, rawText
    }

    init(
        id: String = UUID().uuidString,
        exerciseName: String,
        category: String,
        equipment: String = "Free Weight",
        isCardio: Bool = false,
        weight: Double = 0,
        unit: WeightUnit = .lb,
        sets: Double = 1.0,
        reps: Int? = nil,
        durationMinutes: Double? = nil,
        notes: String? = nil,
        rawText: String? = nil
    ) {
        self.id = id
        self.exerciseName = exerciseName
        self.category = category
        self.equipment = equipment
        self.isCardio = isCardio
        self.weight = weight
        self.unit = unit
        self.sets = sets
        self.reps = reps
        self.durationMinutes = durationMinutes
        self.notes = notes
        self.rawText = rawText
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        exerciseName = try c.decode(String.self, forKey: .exerciseName)
        category = try c.decode(String.self, forKey: .category)
        equipment = try c.decodeIfPresent(String.self, forKey: .equipment) ?? "Free Weight"
        isCardio = try c.decodeIfPresent(Bool.self, forKey: .isCardio) ?? false
        weight = try c.decodeIfPresent(Double.self, forKey: .weight) ?? 0
        unit = try c.decodeIfPresent(WeightUnit.self, forKey: .unit) ?? .lb
        sets = try c.decodeIfPresent(Double.self, forKey: .sets) ?? 1.0
        reps = try c.decodeIfPresent(Int.self, forKey: .reps)
        durationMinutes = try c.decodeIfPresent(Double.self, forKey: .durationMinutes)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        rawText = try c.decodeIfPresent(String.self, forKey: .rawText)
    }

    var muscleCategory: MuscleCategory {
        MuscleCategory(fromString: category)
    }

    func weight(in targetUnit: WeightUnit) -> Double {
        unit.convert(weight, to: targetUnit)
    }

    /// Volume-weighted workload for tracking progression even when weight stays steady (e.g. 75 x 0.5 -> 75 x 1.5)
    var workloadScore: Double {
        if isCardio {
            return durationMinutes ?? weight
        }
        return max(weight(in: .lb), 1.0) * max(sets, 0.25)
    }

    var formattedSummary: String {
        if isCardio {
            var parts: [String] = []
            if let dur = durationMinutes, dur > 0 {
                parts.append("\(NumberFormatters.clean(dur)) min")
            }
            if weight > 0 {
                parts.append("\(NumberFormatters.clean(weight)) floors")
            }
            if parts.isEmpty, let n = notes, !n.isEmpty {
                return n
            }
            return parts.isEmpty ? "Done" : parts.joined(separator: " • ")
        }

        let wStr = weight > 0 ? "\(NumberFormatters.clean(weight)) \(unit.rawValue)" : "BW"
        let sStr = NumberFormatters.clean(sets)
        if let reps, reps > 0 {
            return "\(wStr) × \(sStr) (\(reps)r)"
        }
        return "\(wStr) × \(sStr)"
    }
}

struct WorkoutSession: Codable, Identifiable, Hashable {
    var id: String
    /// ISO date string YYYY-MM-DD
    var date: String
    var isEstimatedDate: Bool
    var title: String
    var notes: String?
    var entries: [WorkoutEntry]

    init(
        id: String = UUID().uuidString,
        date: String = DateFormatters.isoString(from: Date()),
        isEstimatedDate: Bool = false,
        title: String = "Workout",
        notes: String? = nil,
        entries: [WorkoutEntry] = []
    ) {
        self.id = id
        self.date = date
        self.isEstimatedDate = isEstimatedDate
        self.title = title
        self.notes = notes
        self.entries = entries
    }

    var parsedDate: Date {
        DateFormatters.date(from: date) ?? Date()
    }

    var displayDate: String {
        let base = DateFormatters.mediumDisplay(from: parsedDate)
        return isEstimatedDate ? "~\(base)" : base
    }

    var shortDisplayDate: String {
        let base = DateFormatters.shortDisplay(from: parsedDate)
        return isEstimatedDate ? "~\(base)" : base
    }

    var year: Int {
        Calendar.current.component(.year, from: parsedDate)
    }

    var totalSets: Double {
        entries.filter { !$0.isCardio }.reduce(0) { $0 + $1.sets }
    }

    var primaryCategories: [MuscleCategory] {
        var seen = Set<MuscleCategory>()
        var result: [MuscleCategory] = []
        for entry in entries {
            let cat = entry.muscleCategory
            if !seen.contains(cat) {
                seen.insert(cat)
                result.append(cat)
            }
        }
        return result
    }

    mutating func refreshAutoTitleIfDefault() {
        let genericTitles: Set<String> = ["Workout", "Today's Workout", ""]
        guard genericTitles.contains(title) else { return }
        title = Self.inferTitle(from: entries)
    }

    static func inferTitle(from entries: [WorkoutEntry]) -> String {
        let liftCats = entries.filter { !$0.isCardio }.map { $0.muscleCategory }
        if liftCats.isEmpty {
            return entries.contains(where: { $0.isCardio }) ? "Cardio" : "Workout"
        }
        let catSet = Set(liftCats)
        if catSet.isSubset(of: [.legs, .core]) && catSet.contains(.legs) {
            return "Legs"
        }
        if catSet == [.core] {
            return "Core & Abs"
        }
        if catSet.contains(.chest) && catSet.contains(.back) {
            return "Chest & Back"
        }
        if catSet.contains(.chest) && (catSet.contains(.shoulders) || catSet.contains(.triceps)) && !catSet.contains(.back) {
            return "Push (Chest & Shoulders)"
        }
        if catSet.contains(.back) && catSet.contains(.biceps) && !catSet.contains(.chest) && !catSet.contains(.shoulders) {
            return "Pull (Back & Biceps)"
        }
        if catSet.contains(.shoulders) && (catSet.contains(.biceps) || catSet.contains(.triceps)) && !catSet.contains(.chest) && !catSet.contains(.back) {
            return "Shoulders & Arms"
        }
        var ordered: [MuscleCategory] = []
        for c in liftCats where !ordered.contains(c) {
            ordered.append(c)
        }
        if ordered.count == 1 {
            return ordered[0].rawValue
        }
        return "\(ordered[0].rawValue) & \(ordered[1].rawValue)"
    }
}

struct SeedDatabase: Codable {
    var generatedAt: String
    var workoutCount: Int
    var entryCount: Int
    var exercises: [ExerciseDefinition]
    var workouts: [WorkoutSession]
}

enum ExerciseSortMode: String, Codable, CaseIterable, Identifiable {
    case recent = "Last Done"
    case frequent = "Most Logged"
    case muscleGroup = "Muscle Group"
    case alphabetical = "Name (A–Z)"
    case heaviest = "Heaviest"
    case custom = "Custom Order"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .recent: return "RECENT"
        case .frequent: return "FREQ"
        case .muscleGroup: return "MUSCLE"
        case .alphabetical: return "A–Z"
        case .heaviest: return "HEAVY"
        case .custom: return "CUSTOM"
        }
    }
}

struct ExerciseRowSnapshot {
    var latestSessionDate: String?
    var latestShortDate: String?
    var latestEntry: WorkoutEntry?
    var loggedTodayEntry: WorkoutEntry?
    var recentSparkline: [Double]
    var totalSessions: Int
    var recencyScore: Int
    var maxWeight: Double
}

struct SessionDraftRow: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var exerciseInput: String = ""
    var weightText: String = ""
    var unit: WeightUnit = .lb
    var hasExplicitUnit: Bool = false
    var setsText: String = "1"
    var noteText: String = ""
    /// Set to true when user explicitly picked a suggestion or accepted an inline autocorrect
    var isConfirmedName: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, exerciseInput, weightText, unit, hasExplicitUnit, setsText, noteText, isConfirmedName
    }

    init(
        id: String = UUID().uuidString,
        exerciseInput: String = "",
        weightText: String = "",
        unit: WeightUnit = .lb,
        hasExplicitUnit: Bool = false,
        setsText: String = "1",
        noteText: String = "",
        isConfirmedName: Bool = false
    ) {
        self.id = id
        self.exerciseInput = exerciseInput
        self.weightText = weightText
        self.unit = unit
        self.hasExplicitUnit = hasExplicitUnit
        self.setsText = setsText
        self.noteText = noteText
        self.isConfirmedName = isConfirmedName
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        exerciseInput = try c.decodeIfPresent(String.self, forKey: .exerciseInput) ?? ""
        weightText = try c.decodeIfPresent(String.self, forKey: .weightText) ?? ""
        unit = try c.decodeIfPresent(WeightUnit.self, forKey: .unit) ?? .lb
        hasExplicitUnit = try c.decodeIfPresent(Bool.self, forKey: .hasExplicitUnit) ?? false
        setsText = try c.decodeIfPresent(String.self, forKey: .setsText) ?? "1"
        noteText = try c.decodeIfPresent(String.self, forKey: .noteText) ?? ""
        isConfirmedName = try c.decodeIfPresent(Bool.self, forKey: .isConfirmedName) ?? false
    }
}

struct PersistedAppState: Codable {
    var schemaVersion: Int = 3
    var activeWorkoutID: String?
    var exercises: [ExerciseDefinition]
    var workouts: [WorkoutSession]
    var pinnedExercises: [String]?
    var customExerciseOrder: [String]?
    var learnedAliases: [String: String]?
}

enum NumberFormatters {
    static func clean(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(value))
        }
        let rounded2 = (value * 100).rounded() / 100
        if (rounded2 * 10).truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.1f", rounded2)
        }
        return String(format: "%.2f", rounded2)
    }
}

enum DateFormatters {
    private static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let mediumFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, yyyy"
        return f
    }()

    private static let shortFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f
    }()

    static func isoString(from date: Date) -> String {
        isoFormatter.string(from: date)
    }

    static func date(from iso: String) -> Date? {
        isoFormatter.date(from: iso)
    }

    static func mediumDisplay(from date: Date) -> String {
        mediumFormatter.string(from: date)
    }

    static func shortDisplay(from date: Date) -> String {
        shortFormatter.string(from: date)
    }
}
