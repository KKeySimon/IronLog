import Foundation

enum MatchConfidence: Equatable {
    /// Clean exact name, learned alias, or unambiguous standard shorthand (no prompt needed)
    case exact
    /// Typo / approximate spelling — autocorrected to top candidate, should confirm with user
    case fuzzyCorrection
    /// Generic name that matches multiple equipment variants (e.g. "Shoulder press", "Chest flies") — ranked by weight proximity, should confirm
    case ambiguous
    /// Brand-new exercise name not close to existing catalog — ask to create or map
    case newExercise

    var requiresConfirmation: Bool {
        switch self {
        case .exact:
            return false
        case .fuzzyCorrection, .ambiguous, .newExercise:
            return true
        }
    }
}

struct DraftLineAnalysis: Identifiable {
    var id: String = UUID().uuidString
    var lineNumber: Int
    var rawLine: String
    var rawTypedName: String
    var parsedEntry: WorkoutEntry
    var confidence: MatchConfidence
    var topMatch: ExerciseDefinition?
    var alternatives: [ExerciseDefinition]
    var reasonNote: String?
}

enum FuzzyExerciseMatcher {
    /// Unambiguous shorthand phrases -> exact canonical exercise name
    private static let exactShorthands: [String: String] = [
        "bb bench": "Barbell Bench Press",
        "bb bench press": "Barbell Bench Press",
        "barbell bench": "Barbell Bench Press",
        "barbell bench press": "Barbell Bench Press",
        "db bench": "Dumbbell Bench Press",
        "db bench press": "Dumbbell Bench Press",
        "incline bb": "Incline Barbell Bench Press",
        "incline bb bench": "Incline Barbell Bench Press",
        "incline bb bench press": "Incline Barbell Bench Press",
        "bb incline": "Incline Barbell Bench Press",
        "bb incline bench": "Incline Barbell Bench Press",
        "bb incline bench press": "Incline Barbell Bench Press",
        "incline db": "Incline Dumbbell Bench Press",
        "incline db press": "Incline Dumbbell Bench Press",
        "incline db bench": "Incline Dumbbell Bench Press",
        "incline db bench press": "Incline Dumbbell Bench Press",
        "db incline": "Incline Dumbbell Bench Press",
        "db incline press": "Incline Dumbbell Bench Press",
        "db incline bench": "Incline Dumbbell Bench Press",
        "db incline bench press": "Incline Dumbbell Bench Press",
        "decline bb": "Decline Barbell Bench Press",
        "decline bb bench": "Decline Barbell Bench Press",
        "decline bb bench press": "Decline Barbell Bench Press",
        "bb decline": "Decline Barbell Bench Press",
        "bb decline bench press": "Decline Barbell Bench Press",
        "incline smith": "Smith Incline Bench Press",
        "incline smith bench press": "Smith Incline Bench Press",
        "smith incline": "Smith Incline Bench Press",
        "chest press machine": "Chest Press Machine",
        "chest fly machine": "Chest Fly Machine",
        "pec fly": "Chest Fly Machine",
        "cable flies": "Cable Chest Flies",
        "cable chest flies": "Cable Chest Flies",
        "db shoulder press": "Dumbbell Shoulder Press",
        "bb shoulder press": "Barbell Shoulder Press",
        "shoulder press machine": "Shoulder Press Machine",
        "machine shoulder press": "Shoulder Press Machine",
        "db shoulder raise": "Dumbbell Lateral Raises",
        "db shoulder raises": "Dumbbell Lateral Raises",
        "db lateral raise": "Dumbbell Lateral Raises",
        "db lateral raises": "Dumbbell Lateral Raises",
        "cable shoulder raise": "Cable Lateral Raises",
        "cable shoulder raises": "Cable Lateral Raises",
        "cable lateral raise": "Cable Lateral Raises",
        "cable lateral raises": "Cable Lateral Raises",
        "pressure shoulder raise": "Pressure Lateral Raises",
        "pressure shoulder raises": "Pressure Lateral Raises",
        "lat raise machine": "Lateral Raise Machine",
        "lateral raise machine": "Lateral Raise Machine",
        "face pull": "Face Pulls",
        "face pulls": "Face Pulls",
        "rear delt machine": "Rear Delt Machine",
        "lat pulldown": "Lat Pulldown",
        "lat pull down": "Lat Pulldown",
        "lat pull-down": "Lat Pulldown",
        "wide lat pulldown": "Lat Pulldown",
        "lat pushdown": "Lat Pushdown",
        "lat pushdowns": "Lat Pushdown",
        "lat push downs": "Lat Pushdown",
        "pull up": "Pull-Ups",
        "pull ups": "Pull-Ups",
        "pull-up": "Pull-Ups",
        "pull-ups": "Pull-Ups",
        "assisted pull up": "Assisted Pull-Ups",
        "assisted pull ups": "Assisted Pull-Ups",
        "assisted pull-ups": "Assisted Pull-Ups",
        "seated cable row": "Seated Cable Row",
        "seated cable rows": "Seated Cable Row",
        "seated row": "Seated Cable Row",
        "seated rows": "Seated Cable Row",
        "one arm cable row": "One-Arm Cable Row",
        "1 arm cable row": "One-Arm Cable Row",
        "row machine": "Row Machine",
        "seated row machine": "Row Machine",
        "db row": "Dumbbell Row",
        "db rows": "Dumbbell Row",
        "db bicep curl": "Dumbbell Bicep Curl",
        "db bicep curls": "Dumbbell Bicep Curl",
        "bb bicep curl": "Barbell Bicep Curl",
        "ez bar bicep curl": "EZ-Bar Bicep Curl",
        "bb ez bar bicep curl": "EZ-Bar Bicep Curl",
        "ez bar curl": "EZ-Bar Bicep Curl",
        "cable bicep curl": "Cable Bicep Curl",
        "pressure bicep curl": "Pressure Bicep Curl",
        "bicep curl machine": "Bicep Curl Machine",
        "cable hammer curl": "Cable Hammer Curl",
        "cable hammer curls": "Cable Hammer Curl",
        "rope hammer curl": "Cable Hammer Curl",
        "db hammer curl": "Dumbbell Hammer Curl",
        "db hammer curls": "Dumbbell Hammer Curl",
        "forearm curl": "Forearm / Wrist Curl",
        "reverse curl": "Reverse Curl",
        "reverse cable curl": "Reverse Curl",
        "tricep pushdown": "Tricep Pushdown",
        "tricep push down": "Tricep Pushdown",
        "tricep push-down": "Tricep Pushdown",
        "one arm tricep": "One-Arm Cable Tricep",
        "one arm tricep extension": "One-Arm Cable Tricep",
        "one arm tricep pushdown": "One-Arm Cable Tricep",
        "overhead tricep": "Overhead Tricep Extension",
        "overhead tricep extension": "Overhead Tricep Extension",
        "wolverine": "Wolverine Cable Extension",
        "skull crushers": "Skull Crushers",
        "skullcrushers": "Skull Crushers",
        "dips": "Dips",
        "assisted dips": "Assisted Dips",
        "squat": "Barbell Squat",
        "squats": "Barbell Squat",
        "bb squat": "Barbell Squat",
        "smith squats": "Smith Machine Squat",
        "smith machine squats": "Smith Machine Squat",
        "leg press": "Leg Press",
        "leg press machine": "Leg Press",
        "deadlift": "Deadlift",
        "deadlifts": "Deadlift",
        "rdl": "Romanian Deadlift (RDL)",
        "romanian deadlift": "Romanian Deadlift (RDL)",
        "leg extension": "Leg Extension",
        "leg extensions": "Leg Extension",
        "one leg extension": "Single-Leg Extension",
        "single leg extension": "Single-Leg Extension",
        "leg curl": "Leg Curl",
        "leg curls": "Leg Curl",
        "leg curl machine": "Leg Curl",
        "lying leg curl": "Leg Curl",
        "single leg curl": "Single-Leg Curl",
        "one leg curl": "Single-Leg Curl",
        "calf raise": "Calf Raises",
        "calf raises": "Calf Raises",
        "calf raise machine": "Calf Raises",
        "hip thrust": "Hip Thrust",
        "hip thrusts": "Hip Thrust",
        "tibia raise": "Tibialis Raise",
        "sled push": "Sled Push",
        "ab crunch": "Ab Crunch",
        "ab crunches": "Ab Crunch",
        "ab leg raises": "Hanging / Ab Leg Raises",
        "hanging leg raises": "Hanging / Ab Leg Raises",
        "russian twists": "Russian Twists",
        "sit ups": "Sit-Ups",
        "sit-ups": "Sit-Ups",
        "weighted sit-ups": "Sit-Ups",
        "plank": "Plank",
        "planks": "Plank",
        "lower back": "Back Extension",
        "stairmaster": "StairMaster",
        "stair master": "StairMaster",
        "run": "Running",
        "running": "Running",
        "mile run": "Running",
        "biking": "Cycling",
        "cardio": "Cardio"
    ]

    /// Generic equipment-ambiguous names -> candidate canonical exercises (ranked dynamically using weight!)
    private static let ambiguousFamilies: [String: [String]] = [
        "bench": ["Barbell Bench Press", "Dumbbell Bench Press", "Chest Press Machine"],
        "bench press": ["Barbell Bench Press", "Dumbbell Bench Press", "Chest Press Machine"],
        "incline": ["Incline Barbell Bench Press", "Incline Dumbbell Bench Press", "Smith Incline Bench Press"],
        "incline bench": ["Incline Barbell Bench Press", "Incline Dumbbell Bench Press", "Smith Incline Bench Press"],
        "incline bench press": ["Incline Barbell Bench Press", "Incline Dumbbell Bench Press", "Smith Incline Bench Press"],
        "incline press": ["Incline Dumbbell Bench Press", "Incline Barbell Bench Press", "Smith Incline Bench Press"],
        "shoulder press": ["Dumbbell Shoulder Press", "Shoulder Press Machine", "Barbell Shoulder Press"],
        "shoulder presses": ["Dumbbell Shoulder Press", "Shoulder Press Machine", "Barbell Shoulder Press"],
        "shoulder raise": ["Dumbbell Lateral Raises", "Cable Lateral Raises", "Pressure Lateral Raises", "Lateral Raise Machine"],
        "shoulder raises": ["Dumbbell Lateral Raises", "Cable Lateral Raises", "Pressure Lateral Raises", "Lateral Raise Machine"],
        "lateral raise": ["Dumbbell Lateral Raises", "Cable Lateral Raises", "Lateral Raise Machine"],
        "lateral raises": ["Dumbbell Lateral Raises", "Cable Lateral Raises", "Lateral Raise Machine"],
        "chest flies": ["Cable Chest Flies", "Chest Fly Machine"],
        "flies": ["Cable Chest Flies", "Chest Fly Machine"],
        "bicep curl": ["Dumbbell Bicep Curl", "EZ-Bar Bicep Curl", "Barbell Bicep Curl", "Bicep Curl Machine", "Cable Bicep Curl"],
        "bicep curls": ["Dumbbell Bicep Curl", "EZ-Bar Bicep Curl", "Barbell Bicep Curl", "Bicep Curl Machine", "Cable Bicep Curl"],
        "hammer curl": ["Dumbbell Hammer Curl", "Cable Hammer Curl"],
        "hammer curls": ["Dumbbell Hammer Curl", "Cable Hammer Curl"],
        "rows": ["Seated Cable Row", "Row Machine", "Dumbbell Row", "One-Arm Cable Row"],
        "row": ["Seated Cable Row", "Row Machine", "Dumbbell Row", "One-Arm Cable Row"]
    ]

    static func analyzeDraft(
        text: String,
        catalog: [ExerciseDefinition],
        snapshots: [String: ExerciseRowSnapshot],
        learnedAliases: [String: String]
    ) -> [DraftLineAnalysis] {
        let rawLines = text.components(separatedBy: .newlines)
        var results: [DraftLineAnalysis] = []

        for (idx, raw) in rawLines.enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let item = analyzeSingleLine(
                line: trimmed,
                lineNumber: idx + 1,
                catalog: catalog,
                snapshots: snapshots,
                learnedAliases: learnedAliases
            ) {
                results.append(item)
            }
        }
        return results
    }

    /// Live autocomplete pills while typing an exercise name in a Session row
    static func autocompleteSuggestions(
        for rawInput: String,
        catalog: [ExerciseDefinition],
        snapshots: [String: ExerciseRowSnapshot],
        limit: Int = 4
    ) -> [ExerciseDefinition] {
        let q = normalizeKey(rawInput)
        guard q.count >= 2 else { return [] }
        let expanded = expandAbbreviations(q)
        let qTokens = expanded.split(separator: " ").map(String.init)

        // Substring / token prefix matches first, then fuzzy matches
        let substringMatches = catalog.filter { ex in
            let norm = normalizeKey(ex.name)
            if norm.contains(expanded) || norm.contains(q) { return true }
            return qTokens.allSatisfy { tok in
                norm.split(separator: " ").contains { $0.hasPrefix(tok) }
            }
        }
        .sorted { (snapshots[$0.name]?.recencyScore ?? 0) > (snapshots[$1.name]?.recencyScore ?? 0) }

        if substringMatches.count >= limit {
            return Array(substringMatches.prefix(limit))
        }

        var result = substringMatches
        let existingNames = Set(result.map(\.name))
        let fuzzy = scoreCandidates(query: q, weight: 0, catalog: catalog, snapshots: snapshots)
            .filter { $0.score >= 0.45 && !existingNames.contains($0.exercise.name) }
            .map(\.exercise)
        result.append(contentsOf: fuzzy.prefix(limit - result.count))
        return result
    }

    /// Analyzes a structured SessionDraftRow (supporting both separate boxes and inline numbers typed into the name box)
    static func analyzeStructuredRow(
        row: SessionDraftRow,
        rowNumber: Int,
        catalog: [ExerciseDefinition],
        snapshots: [String: ExerciseRowSnapshot],
        learnedAliases: [String: String]
    ) -> DraftLineAnalysis? {
        let rawInput = row.exerciseInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawInput.isEmpty else { return nil }

        let explicitWeight = Double(row.weightText.trimmingCharacters(in: .whitespaces))
        let explicitSets = Double(row.setsText.trimmingCharacters(in: .whitespaces))
        let cleanNote = row.noteText.trimmingCharacters(in: .whitespacesAndNewlines)

        // If user typed "Bb bench 75 x 1.5" into the exercise box and left weight blank, parse the whole string
        if explicitWeight == nil && rawInput.range(of: #"\s+\d+(\.\d+)?(\s*[x×]\s*\d+(\.\d+)?)?$"#, options: .regularExpression) != nil {
            if var parsed = analyzeSingleLine(
                line: rawInput,
                lineNumber: rowNumber,
                catalog: catalog,
                snapshots: snapshots,
                learnedAliases: learnedAliases
            ) {
                if !cleanNote.isEmpty {
                    parsed.parsedEntry.notes = cleanNote
                }
                return parsed
            }
        }

        let wVal = max(0, explicitWeight ?? 0)
        let sVal = max(0.25, explicitSets ?? 1.0)
        let syntheticLine = wVal > 0 ? "\(rawInput) \(NumberFormatters.clean(wVal)) x \(NumberFormatters.clean(sVal))" : "\(rawInput) x \(NumberFormatters.clean(sVal))"

        guard var analysis = analyzeSingleLine(
            line: syntheticLine,
            lineNumber: rowNumber,
            catalog: catalog,
            snapshots: snapshots,
            learnedAliases: learnedAliases
        ) else {
            return nil
        }

        analysis.rawTypedName = rawInput
        analysis.parsedEntry.weight = wVal
        analysis.parsedEntry.sets = sVal
        if row.hasExplicitUnit {
            analysis.parsedEntry.unit = row.unit
        } else if let inlineUnit = QuickLineParser.detectExplicitUnit(in: rawInput) {
            analysis.parsedEntry.unit = inlineUnit
        } else {
            analysis.parsedEntry.unit = inferUnitFromContext(
                weight: wVal,
                exerciseName: analysis.parsedEntry.exerciseName,
                snapshots: snapshots,
                fallback: row.unit
            )
        }
        if analysis.parsedEntry.isCardio && wVal > 0 && analysis.parsedEntry.durationMinutes == nil {
            analysis.parsedEntry.durationMinutes = wVal
            analysis.parsedEntry.weight = 0
        }
        analysis.parsedEntry.notes = cleanNote.isEmpty ? nil : cleanNote
        if row.isConfirmedName, let exact = catalog.first(where: { $0.name.caseInsensitiveCompare(rawInput) == .orderedSame }) {
            analysis.topMatch = exact
            analysis.confidence = .exact
            analysis.parsedEntry.exerciseName = exact.name
            analysis.parsedEntry.category = exact.category
            analysis.parsedEntry.equipment = exact.equipment
            analysis.parsedEntry.isCardio = exact.isCardio
            if !row.hasExplicitUnit {
                analysis.parsedEntry.unit = inferUnitFromContext(
                    weight: wVal,
                    exerciseName: exact.name,
                    snapshots: snapshots,
                    fallback: row.unit
                )
            }
        }
        return analysis
    }

    static func inferUnitFromContext(
        weight: Double,
        exerciseName: String,
        snapshots: [String: ExerciseRowSnapshot],
        fallback: WeightUnit = .lb
    ) -> WeightUnit {
        guard let prev = snapshots[exerciseName]?.latestEntry, prev.weight > 0 else {
            return fallback
        }
        guard weight > 0 else {
            return prev.unit
        }
        // Check if entered number matches previous entry's unit scale or the opposite unit scale
        let prevInLb = prev.weight(in: .lb)
        let asPrevUnitInLb = prev.unit.convert(weight, to: .lb)
        let otherUnit: WeightUnit = (prev.unit == .lb) ? .kg : .lb
        let asOtherUnitInLb = otherUnit.convert(weight, to: .lb)

        let ratioSame = min(asPrevUnitInLb, prevInLb) / max(asPrevUnitInLb, prevInLb)
        let ratioOther = min(asOtherUnitInLb, prevInLb) / max(asOtherUnitInLb, prevInLb)

        // Only flip away from the exercise's usual unit if the other unit is a dramatically closer match
        if ratioOther > ratioSame + 0.28 && ratioOther >= 0.72 {
            return otherUnit
        }
        return prev.unit
    }

    static func analyzeSingleLine(
        line: String,
        lineNumber: Int = 1,
        catalog: [ExerciseDefinition],
        snapshots: [String: ExerciseRowSnapshot],
        learnedAliases: [String: String]
    ) -> DraftLineAnalysis? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        guard var baseEntry = QuickLineParser.parse(line: trimmed, catalog: catalog) else {
            return nil
        }
        let explicitUnit = QuickLineParser.detectExplicitUnit(in: trimmed)

        let rawName = extractRawExerciseName(from: trimmed)
        let normKey = normalizeKey(rawName)
        guard !normKey.isEmpty else { return nil }

        let byName = Dictionary(uniqueKeysWithValues: catalog.map { ($0.name.lowercased(), $0) })

        // 1. Check user's learned aliases first
        if let learnedTarget = learnedAliases[normKey],
           let def = byName[learnedTarget.lowercased()] {
            applyExercise(def, to: &baseEntry, explicitUnit: explicitUnit, snapshots: snapshots)
            return DraftLineAnalysis(
                lineNumber: lineNumber,
                rawLine: trimmed,
                rawTypedName: rawName,
                parsedEntry: baseEntry,
                confidence: .exact,
                topMatch: def,
                alternatives: topAlternatives(excluding: def.name, query: normKey, weight: baseEntry.weight, catalog: catalog, snapshots: snapshots),
                reasonNote: nil
            )
        }

        // 2. Check exact match against canonical catalog names
        if let exactDef = byName[normKey] {
            applyExercise(exactDef, to: &baseEntry, explicitUnit: explicitUnit, snapshots: snapshots)
            return DraftLineAnalysis(
                lineNumber: lineNumber,
                rawLine: trimmed,
                rawTypedName: rawName,
                parsedEntry: baseEntry,
                confidence: .exact,
                topMatch: exactDef,
                alternatives: topAlternatives(excluding: exactDef.name, query: normKey, weight: baseEntry.weight, catalog: catalog, snapshots: snapshots),
                reasonNote: nil
            )
        }

        // 3. Check ambiguous generic family BEFORE shorthand fallback so "Chest flies 145" or "Shoulder press 65" gets smart weight-ranking & confirmation
        if let familyNames = ambiguousFamilies[normKey] {
            let candidates = familyNames.compactMap { byName[$0.lowercased()] }
            let ranked = rankByWeightAndRecency(candidates: candidates, weight: baseEntry.weight, explicitUnit: explicitUnit, snapshots: snapshots)
            if let best = ranked.first {
                applyExercise(best, to: &baseEntry, explicitUnit: explicitUnit, snapshots: snapshots)
                return DraftLineAnalysis(
                    lineNumber: lineNumber,
                    rawLine: trimmed,
                    rawTypedName: rawName,
                    parsedEntry: baseEntry,
                    confidence: .ambiguous,
                    topMatch: best,
                    alternatives: Array(ranked.dropFirst()),
                    reasonNote: "Multiple \(rawName.lowercased()) variations exist"
                )
            }
        }

        // 4. Check unambiguous clean shorthands
        if let canonicalName = exactShorthands[normKey],
           let def = byName[canonicalName.lowercased()] {
            applyExercise(def, to: &baseEntry, explicitUnit: explicitUnit, snapshots: snapshots)
            return DraftLineAnalysis(
                lineNumber: lineNumber,
                rawLine: trimmed,
                rawTypedName: rawName,
                parsedEntry: baseEntry,
                confidence: .exact,
                topMatch: def,
                alternatives: topAlternatives(excluding: def.name, query: normKey, weight: baseEntry.weight, catalog: catalog, snapshots: snapshots),
                reasonNote: nil
            )
        }

        // 5. Fuzzy similarity scoring across all exercises + shorthand keys!
        let scored = scoreCandidates(query: normKey, weight: baseEntry.weight, catalog: catalog, snapshots: snapshots)
        if let best = scored.first {
            let alts = scored.dropFirst().prefix(4).map(\.exercise)
            if best.score >= 0.66 {
                applyExercise(best.exercise, to: &baseEntry, explicitUnit: explicitUnit, snapshots: snapshots)
                return DraftLineAnalysis(
                    lineNumber: lineNumber,
                    rawLine: trimmed,
                    rawTypedName: rawName,
                    parsedEntry: baseEntry,
                    confidence: .fuzzyCorrection,
                    topMatch: best.exercise,
                    alternatives: Array(alts),
                    reasonNote: "Autocorrected from \"\(rawName)\""
                )
            } else {
                // Brand new exercise name
                return DraftLineAnalysis(
                    lineNumber: lineNumber,
                    rawLine: trimmed,
                    rawTypedName: rawName,
                    parsedEntry: baseEntry,
                    confidence: .newExercise,
                    topMatch: nil,
                    alternatives: scored.prefix(4).map(\.exercise),
                    reasonNote: "New activity not in your list yet"
                )
            }
        }

        return DraftLineAnalysis(
            lineNumber: lineNumber,
            rawLine: trimmed,
            rawTypedName: rawName,
            parsedEntry: baseEntry,
            confidence: .newExercise,
            topMatch: nil,
            alternatives: [],
            reasonNote: "New activity"
        )
    }

    // MARK: - Fuzzy & Weight-Proximity Scoring

    private static func scoreCandidates(
        query: String,
        weight: Double,
        catalog: [ExerciseDefinition],
        snapshots: [String: ExerciseRowSnapshot]
    ) -> [(exercise: ExerciseDefinition, score: Double)] {
        let expandedQuery = expandAbbreviations(query)
        let qTokens = Set(expandedQuery.split(separator: " ").map(String.init))

        // Also map shorthand phrases so typos of shorthands (e.g. "bb bench lress", "lat pulldwn", "chest flu machine") match their canonical target with high accuracy!
        var bestAliasBoostByCanonical: [String: Double] = [:]
        for (alias, canonical) in exactShorthands {
            let sim = stringSimilarity(query, alias)
            if sim > (bestAliasBoostByCanonical[canonical] ?? 0) {
                bestAliasBoostByCanonical[canonical] = sim
            }
        }

        var scored: [(ExerciseDefinition, Double)] = []
        for ex in catalog {
            let targetNorm = normalizeKey(ex.name)
            let directSim = stringSimilarity(expandedQuery, targetNorm)
            let aliasSim = bestAliasBoostByCanonical[ex.name] ?? 0

            let exTokens = Set(targetNorm.split(separator: " ").map(String.init))
            let tokenSim = fuzzyTokenOverlap(qTokens: qTokens, targetTokens: exTokens)

            var combined = max(directSim, aliasSim, tokenSim * 0.92)

            // Weight-scale compatibility bonus (+0.08 max) when candidate has close similarity
            if combined >= 0.48 && weight > 0, let snap = snapshots[ex.name], let lastW = snap.latestEntry?.weight, lastW > 0 {
                let ratio = min(weight, lastW) / max(weight, lastW)
                combined += ratio * 0.07
            }

            scored.append((ex, combined))
        }

        return scored.sorted { a, b in
            if abs(a.1 - b.1) > 0.005 { return a.1 > b.1 }
            let sa = snapshots[a.0.name]?.recencyScore ?? 0
            let sb = snapshots[b.0.name]?.recencyScore ?? 0
            return sa > sb
        }
    }

    private static func rankByWeightAndRecency(
        candidates: [ExerciseDefinition],
        weight: Double,
        explicitUnit: WeightUnit? = nil,
        snapshots: [String: ExerciseRowSnapshot]
    ) -> [ExerciseDefinition] {
        candidates.sorted { a, b in
            let sa = snapshots[a.name]
            let sb = snapshots[b.name]
            if weight > 0 {
                let unitA = explicitUnit ?? sa?.latestEntry?.unit ?? .lb
                let unitB = explicitUnit ?? sb?.latestEntry?.unit ?? .lb
                let inputLbA = unitA.convert(weight, to: .lb)
                let inputLbB = unitB.convert(weight, to: .lb)
                let wa = sa?.latestEntry?.weight(in: .lb) ?? sa?.maxWeight ?? 0
                let wb = sb?.latestEntry?.weight(in: .lb) ?? sb?.maxWeight ?? 0
                if wa > 0 && wb > 0 {
                    let ratioA = min(inputLbA, wa) / max(inputLbA, wa)
                    let ratioB = min(inputLbB, wb) / max(inputLbB, wb)
                    if abs(ratioA - ratioB) > 0.12 {
                        return ratioA > ratioB
                    }
                }
            }
            return (sa?.recencyScore ?? 0) > (sb?.recencyScore ?? 0)
        }
    }

    private static func topAlternatives(
        excluding excludedName: String,
        query: String,
        weight: Double,
        catalog: [ExerciseDefinition],
        snapshots: [String: ExerciseRowSnapshot]
    ) -> [ExerciseDefinition] {
        scoreCandidates(query: query, weight: weight, catalog: catalog, snapshots: snapshots)
            .filter { $0.exercise.name != excludedName }
            .prefix(3)
            .map(\.exercise)
    }

    private static func applyExercise(
        _ def: ExerciseDefinition,
        to entry: inout WorkoutEntry,
        explicitUnit: WeightUnit?,
        snapshots: [String: ExerciseRowSnapshot]
    ) {
        entry.exerciseName = def.name
        entry.category = def.category
        entry.equipment = def.equipment
        entry.isCardio = def.isCardio
        if let explicitUnit {
            entry.unit = explicitUnit
        } else {
            entry.unit = inferUnitFromContext(
                weight: entry.weight,
                exerciseName: def.name,
                snapshots: snapshots,
                fallback: entry.unit
            )
        }
    }

    // MARK: - String Normalization & Edit Distance

    static func extractRawExerciseName(from line: String) -> String {
        let withoutParens = line.replacingOccurrences(of: #"\([^)]*\)"#, with: " ", options: .regularExpression)
        let withoutInlineNote = withoutParens.replacingOccurrences(
            of: #"\b(try|do|stay|focus on|don't increase|start w)\b.*$"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        let collapsed = withoutInlineNote.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)

        // Leading number like "35 bench"
        if let leadMatch = collapsed.range(of: #"^\d+(?:\.\d+)?\s*(?:kg|lbs?)?\s+"#, options: [.regularExpression, .caseInsensitive]),
           !collapsed.lowercased().hasPrefix("1 arm") {
            return String(collapsed[leadMatch.upperBound...]).trimmingCharacters(in: .whitespaces)
        }

        if let trailNum = collapsed.range(of: #"\s+[-+]?\d+(?:\.\d+)?.*$"#, options: .regularExpression) {
            return String(collapsed[..<trailNum.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        if let trailX = collapsed.range(of: #"\s+[x×]\s*\d+.*$"#, options: [.regularExpression, .caseInsensitive]) {
            return String(collapsed[..<trailX.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        return collapsed
    }

    static func normalizeKey(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: #"[^a-z0-9\s]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func expandAbbreviations(_ norm: String) -> String {
        let map: [String: String] = [
            "bb": "barbell",
            "db": "dumbbell",
            "inc": "incline",
            "dec": "decline",
            "shldr": "shoulder",
            "lat": "lateral",
            "mach": "machine",
            "ext": "extension",
            "tri": "tricep",
            "bi": "bicep",
            "rdl": "romanian deadlift"
        ]
        return norm.split(separator: " ").map { tok in
            let s = String(tok)
            return map[s] ?? s
        }.joined(separator: " ")
    }

    private static func fuzzyTokenOverlap(qTokens: Set<String>, targetTokens: Set<String>) -> Double {
        guard !qTokens.isEmpty && !targetTokens.isEmpty else { return 0 }
        var totalBest = 0.0
        for qt in qTokens {
            var best = 0.0
            for tt in targetTokens {
                let s = stringSimilarity(qt, tt)
                if s > best { best = s }
            }
            totalBest += best
        }
        let recallLike = totalBest / Double(qTokens.count)
        let lengthPenalty = min(1.0, Double(qTokens.count + 1) / Double(max(targetTokens.count, 1)))
        return recallLike * (0.75 + 0.25 * lengthPenalty)
    }

    /// Normalized Levenshtein similarity in [0, 1]
    static func stringSimilarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1.0 }
        let ac = Array(a)
        let bc = Array(b)
        if ac.isEmpty || bc.isEmpty { return 0.0 }

        let m = ac.count
        let n = bc.count
        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)

        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = (ac[i - 1] == bc[j - 1]) ? 0 : 1
                curr[j] = min(
                    prev[j] + 1,
                    curr[j - 1] + 1,
                    prev[j - 1] + cost
                )
            }
            prev = curr
        }

        let dist = prev[n]
        return 1.0 - (Double(dist) / Double(max(m, n)))
    }
}
