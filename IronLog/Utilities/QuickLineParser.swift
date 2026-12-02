import Foundation

/// Parses quick gym shorthand lines like:
/// - "Bb bench press 80 x 1.5 (try 85)"
/// - "Db shoulder raises 22.5 x 2"
/// - "Squats 95 x 1"
/// - "Stairmaster 15 min 60 floors"
enum QuickLineParser {
    static func parse(line: String, catalog: [ExerciseDefinition]) -> WorkoutEntry? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Extract parenthetical notes
        var notes: [String] = []
        let parenRegex = try? NSRegularExpression(pattern: #"\(([^)]+)\)"#)
        let fullRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        if let matches = parenRegex?.matches(in: trimmed, range: fullRange) {
            for m in matches {
                if let r = Range(m.range(at: 1), in: trimmed) {
                    let text = String(trimmed[r]).trimmingCharacters(in: .whitespaces)
                    if !text.isEmpty {
                        notes.append(text)
                    }
                }
            }
        }

        let withoutParens = parenRegex?.stringByReplacingMatches(in: trimmed, range: fullRange, withTemplate: " ") ?? trimmed
        let normalized = withoutParens.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)

        // Extract inline "try X" / "do X" / "stay"
        var corePart = normalized
        if let inlineRange = normalized.range(of: #"\b(try|do|stay|focus on|don't increase|start w)\b.*$"#, options: [.regularExpression, .caseInsensitive]) {
            let inlineNote = String(normalized[inlineRange]).trimmingCharacters(in: .whitespaces)
            if !notes.contains(inlineNote) {
                notes.append(inlineNote)
            }
            corePart = String(normalized[..<inlineRange.lowerBound]).trimmingCharacters(in: .whitespaces)
        }

        // Split name prefix from trailing numeric expression
        var rawName = corePart
        var numberPart = ""
        if let numMatch = corePart.range(of: #"\s+([-]?\d+(?:\.\d+)?.*)$"#, options: .regularExpression) {
            rawName = String(corePart[..<numMatch.lowerBound]).trimmingCharacters(in: .whitespaces)
            numberPart = String(corePart[numMatch.lowerBound...]).trimmingCharacters(in: .whitespaces)
        } else if let xOnlyMatch = corePart.range(of: #"\s+(x\s*\d+(?:\.\d+)?)$"#, options: [.regularExpression, .caseInsensitive]) {
            rawName = String(corePart[..<xOnlyMatch.lowerBound]).trimmingCharacters(in: .whitespaces)
            numberPart = String(corePart[xOnlyMatch.lowerBound...]).trimmingCharacters(in: .whitespaces)
        }

        let matchedExercise = matchExercise(rawName: rawName, catalog: catalog)
        let exerciseName = matchedExercise?.name ?? titleCasedExercise(rawName)
        let category = matchedExercise?.category ?? inferCategory(from: rawName)
        let equipment = matchedExercise?.equipment ?? inferEquipment(from: rawName)
        let isCardio = matchedExercise?.isCardio ?? (category == "Cardio")

        if isCardio {
            var duration: Double?
            var floors: Double = 0
            if let minMatch = extractFirstDouble(pattern: #"(\d+(?:\.\d+)?)\s*min"#, in: trimmed) {
                duration = minMatch
            }
            if let floorMatch = extractFirstDouble(pattern: #"(\d+)\s*floors?"#, in: trimmed) {
                floors = floorMatch
            }
            return WorkoutEntry(
                exerciseName: exerciseName,
                category: category,
                equipment: equipment,
                isCardio: true,
                weight: floors,
                sets: 1,
                durationMinutes: duration,
                notes: notes.isEmpty ? trimmed : notes.joined(separator: "; "),
                rawText: trimmed
            )
        }

        var weight: Double = 0
        var sets: Double = 1.0
        var reps: Int?
        let explicitUnit = detectExplicitUnit(in: trimmed)

        if let repsHint = extractFirstDouble(pattern: #"(\d+)\s*reps?"#, in: trimmed) {
            reps = Int(repsHint)
        }

        if let wx = extractPair(pattern: #"([-]?\d+(?:\.\d+)?)\s*(?:lbs?|kg)?\s*[x×]\s*(\d+(?:\.\d+)?)"#, in: numberPart) {
            weight = abs(wx.0)
            sets = wx.1
        } else if let onlyX = extractFirstDouble(pattern: #"^[x×]\s*(\d+(?:\.\d+)?)"#, in: numberPart) {
            weight = 0
            sets = onlyX
        } else if let single = extractFirstDouble(pattern: #"([-]?\d+(?:\.\d+)?)"#, in: numberPart) {
            weight = abs(single)
            sets = 1.0
        }

        return WorkoutEntry(
            exerciseName: exerciseName,
            category: category,
            equipment: equipment,
            isCardio: false,
            weight: weight,
            unit: explicitUnit ?? .lb,
            sets: sets,
            reps: reps,
            notes: notes.isEmpty ? nil : notes.joined(separator: "; "),
            rawText: trimmed
        )
    }

    static func detectExplicitUnit(in text: String) -> WeightUnit? {
        let lower = text.lowercased()
        if lower.range(of: #"\d+\s*kg\b|\bkg\b"#, options: .regularExpression) != nil {
            return .kg
        }
        if lower.range(of: #"\d+\s*lbs?\b|\blbs?\b"#, options: .regularExpression) != nil {
            return .lb
        }
        return nil
    }

    static func matchExercise(rawName: String, catalog: [ExerciseDefinition]) -> ExerciseDefinition? {
        let lower = rawName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lower.isEmpty else { return nil }

        // Exact case-insensitive match first
        if let exact = catalog.first(where: { $0.name.lowercased() == lower }) {
            return exact
        }

        // Common shorthand aliases matching the user's workout log habits
        let aliasMap: [(pattern: String, canonical: String)] = [
            ("bb bench", "Barbell Bench Press"),
            ("bench press", "Barbell Bench Press"),
            ("db bench", "Dumbbell Bench Press"),
            ("incline bb", "Incline Barbell Bench Press"),
            ("bb incline", "Incline Barbell Bench Press"),
            ("incline db", "Incline Dumbbell Bench Press"),
            ("db incline", "Incline Dumbbell Bench Press"),
            ("decline bb", "Decline Barbell Bench Press"),
            ("bb decline", "Decline Barbell Bench Press"),
            ("cable flies", "Cable Chest Flies"),
            ("chest flies", "Cable Chest Flies"),
            ("chest fly machine", "Chest Fly Machine"),
            ("db shoulder press", "Dumbbell Shoulder Press"),
            ("bb shoulder press", "Barbell Shoulder Press"),
            ("shoulder press machine", "Shoulder Press Machine"),
            ("machine shoulder press", "Shoulder Press Machine"),
            ("db shoulder raise", "Dumbbell Lateral Raises"),
            ("shoulder raise", "Dumbbell Lateral Raises"),
            ("lateral raise", "Dumbbell Lateral Raises"),
            ("cable shoulder raise", "Cable Lateral Raises"),
            ("cable lateral", "Cable Lateral Raises"),
            ("pressure shoulder", "Pressure Lateral Raises"),
            ("face pull", "Face Pulls"),
            ("lat pulldown", "Lat Pulldown"),
            ("lat pull down", "Lat Pulldown"),
            ("lat pull-down", "Lat Pulldown"),
            ("lat pushdown", "Lat Pushdown"),
            ("assisted pull", "Assisted Pull-Ups"),
            ("pull up", "Pull-Ups"),
            ("pull-up", "Pull-Ups"),
            ("one arm cable row", "One-Arm Cable Row"),
            ("1 arm cable row", "One-Arm Cable Row"),
            ("seated cable row", "Seated Cable Row"),
            ("seated row", "Seated Cable Row"),
            ("row machine", "Row Machine"),
            ("ez bar", "EZ-Bar Bicep Curl"),
            ("bb bicep", "Barbell Bicep Curl"),
            ("pressure bicep", "Pressure Bicep Curl"),
            ("db bicep", "Dumbbell Bicep Curl"),
            ("bicep curl", "Dumbbell Bicep Curl"),
            ("cable hammer", "Cable Hammer Curl"),
            ("rope hammer", "Cable Hammer Curl"),
            ("db hammer", "Dumbbell Hammer Curl"),
            ("hammer curl", "Dumbbell Hammer Curl"),
            ("wolverine", "Wolverine Cable Extension"),
            ("one arm tricep", "One-Arm Cable Tricep"),
            ("sideway", "One-Arm Cable Tricep"),
            ("overhead tricep", "Overhead Tricep Extension"),
            ("skull", "Skull Crushers"),
            ("tricep push", "Tricep Pushdown"),
            ("squat", "Barbell Squat"),
            ("rdl", "Romanian Deadlift (RDL)"),
            ("deadlift", "Deadlift"),
            ("one leg extension", "Single-Leg Extension"),
            ("single leg extension", "Single-Leg Extension"),
            ("leg extension", "Leg Extension"),
            ("leg curl", "Leg Curl"),
            ("calf", "Calf Raises"),
            ("hip thrust", "Hip Thrust"),
            ("stair", "StairMaster"),
            ("run", "Running"),
            ("mile", "Running")
        ]

        for (pattern, canonical) in aliasMap {
            if lower.contains(pattern), let found = catalog.first(where: { $0.name == canonical }) {
                return found
            }
        }

        // Token overlap fallback
        let queryTokens = Set(lower.split(separator: " ").map(String.init))
        var best: (ExerciseDefinition, Int)?
        for ex in catalog {
            let exTokens = Set(ex.name.lowercased().split(separator: " ").map(String.init))
            let overlap = queryTokens.intersection(exTokens).count
            if overlap >= 2 {
                if best == nil || overlap > best!.1 {
                    best = (ex, overlap)
                }
            }
        }
        return best?.0
    }

    private static func titleCasedExercise(_ s: String) -> String {
        s.split(separator: " ").map { word in
            let lower = word.lowercased()
            if lower == "bb" { return "Barbell" }
            if lower == "db" { return "Dumbbell" }
            if lower == "rdl" { return "RDL" }
            return word.prefix(1).uppercased() + word.dropFirst().lowercased()
        }.joined(separator: " ")
    }

    private static func inferCategory(from name: String) -> String {
        let l = name.lowercased()
        if l.contains("bench") || l.contains("chest") || l.contains("flies") || l.contains("pec") { return "Chest" }
        if l.contains("shoulder") || l.contains("lateral") || l.contains("face pull") || l.contains("delt") { return "Shoulders" }
        if l.contains("lat") || l.contains("row") || l.contains("pull") { return "Back" }
        if l.contains("curl") || l.contains("forearm") { return "Biceps" }
        if l.contains("tricep") || l.contains("skull") || l.contains("dip") { return "Triceps" }
        if l.contains("squat") || l.contains("leg") || l.contains("deadlift") || l.contains("rdl") || l.contains("calf") || l.contains("glute") || l.contains("hip") { return "Legs" }
        if l.contains("ab") || l.contains("crunch") || l.contains("plank") || l.contains("twist") || l.contains("sit") { return "Core" }
        if l.contains("run") || l.contains("stair") || l.contains("cardio") || l.contains("bike") { return "Cardio" }
        return "Other"
    }

    private static func inferEquipment(from name: String) -> String {
        let l = name.lowercased()
        if l.contains("bb") || l.contains("barbell") { return "Barbell" }
        if l.contains("db") || l.contains("dumbbell") { return "Dumbbell" }
        if l.contains("cable") || l.contains("pulldown") || l.contains("pushdown") { return "Cable" }
        if l.contains("machine") { return "Machine" }
        if l.contains("smith") { return "Smith Machine" }
        return "Free Weight"
    }

    private static func extractFirstDouble(pattern: String, in text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = regex.firstMatch(in: text, range: range),
              m.numberOfRanges > 1,
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return Double(text[r])
    }

    private static func extractPair(pattern: String, in text: String) -> (Double, Double)? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = regex.firstMatch(in: text, range: range),
              m.numberOfRanges > 2,
              let r1 = Range(m.range(at: 1), in: text),
              let r2 = Range(m.range(at: 2), in: text),
              let d1 = Double(text[r1]),
              let d2 = Double(text[r2]) else { return nil }
        return (d1, d2)
    }
}
