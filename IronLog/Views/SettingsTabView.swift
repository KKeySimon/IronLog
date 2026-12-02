import SwiftUI
import UniformTypeIdentifiers

struct BackupJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ExportCSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var csvText: String

    init(csvText: String) {
        self.csvText = csvText
    }

    init(configuration: ReadConfiguration) throws {
        if let d = configuration.file.regularFileContents, let s = String(data: d, encoding: .utf8) {
            self.csvText = s
        } else {
            self.csvText = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(csvText.utf8))
    }
}

struct SettingsTabView: View {
    @Environment(WorkoutStore.self) private var store

    @State private var exportingJSON = false
    @State private var exportingCSV = false
    @State private var importingJSON = false
    @State private var replaceOnImport = false
    @State private var statusBanner: String?
    @State private var showingNewExercise = false
    @State private var showingPasteNotesSheet = false
    @State private var showingResetConfirmation = false

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Data")
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.6)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 12)

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if let statusBanner {
                            HStack {
                                Text(statusBanner)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                                Button("Dismiss") {
                                    self.statusBanner = nil
                                }
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Theme.muted)
                            }
                            .padding(12)
                            .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 8))
                            .padding(.horizontal, 16)
                        }

                        // Appearance Section
                        VStack(alignment: .leading, spacing: 8) {
                            sectionHeader("APPEARANCE")
                            HStack(spacing: 8) {
                                ForEach(AppearancePreference.allCases) { pref in
                                    let active = store.appearance == pref
                                    Button {
                                        store.appearance = pref
                                        store.triggerHaptic(.light)
                                    } label: {
                                        Text(pref.rawValue)
                                            .font(.system(size: 13, weight: active ? .bold : .medium, design: .monospaced))
                                            .foregroundStyle(active ? Theme.inkInverted : Theme.ink)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(
                                                active ? Theme.ink : Theme.surface,
                                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .stroke(Theme.border, lineWidth: active ? 0 : 1)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }

                        // Summary Ledger
                        VStack(alignment: .leading, spacing: 0) {
                            sectionHeader("LOCAL LEDGER")
                            ledgerStatRow(label: "Workouts", value: "\(store.workouts.count)")
                            ledgerStatRow(label: "Exercises", value: "\(store.exercises.count)")
                            ledgerStatRow(label: "Total Sets", value: NumberFormatters.clean(store.totalLoggedSets))
                            if let first = store.workouts.last, let latest = store.workouts.first {
                                ledgerStatRow(label: "Span", value: "\(first.date) → \(latest.date)")
                            }
                        }

                        // Backup & Tools
                        VStack(alignment: .leading, spacing: 0) {
                            sectionHeader("BACKUP & IMPORT")
                            actionRow("Export JSON Backup") { exportingJSON = true }
                            actionRow("Export CSV Spreadsheet") { exportingCSV = true }
                            actionRow(replaceOnImport ? "Restore JSON Backup (Replace)" : "Import JSON Backup (Merge)") {
                                importingJSON = true
                            }
                            HStack {
                                Text("Replace existing data on JSON import")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.muted)
                                Spacer()
                                Toggle("", isOn: $replaceOnImport)
                                    .labelsHidden()
                                    .tint(Theme.ink)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            Rectangle().fill(Theme.border).frame(height: 1).padding(.leading, 16)

                            actionRow("Paste Workout from Apple Notes") { showingPasteNotesSheet = true }
                            actionRow("Remove Obvious Outliers") {
                                let removed = store.removeObviousOutliers()
                                statusBanner = removed > 0
                                    ? "Removed \(removed) outlier \(removed == 1 ? "entry" : "entries")."
                                    : "No obvious outliers found — ledger is clean."
                            }
                            actionRow("Create Custom Exercise") { showingNewExercise = true }
                        }

                        // Reset
                        VStack(alignment: .leading, spacing: 0) {
                            sectionHeader("RESET")
                            Button {
                                showingResetConfirmation = true
                            } label: {
                                HStack {
                                    Text("Reset to Initial 2023–2026 Seed")
                                        .font(.system(size: 14))
                                        .foregroundStyle(.red)
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                            }
                            .buttonStyle(.plain)
                            Rectangle().fill(Theme.border).frame(height: 1)
                        }
                    }
                    .padding(.vertical, 18)
                }
            }
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .fileExporter(
                isPresented: $exportingJSON,
                document: BackupJSONDocument(data: store.exportJSONData() ?? Data()),
                contentType: .json,
                defaultFilename: "IronLog-Backup-\(DateFormatters.isoString(from: Date()))"
            ) { result in
                if case .success = result {
                    statusBanner = "Saved JSON backup."
                }
            }
            .fileExporter(
                isPresented: $exportingCSV,
                document: ExportCSVDocument(csvText: store.exportCSVString()),
                contentType: .commaSeparatedText,
                defaultFilename: "IronLog-Workouts-\(DateFormatters.isoString(from: Date()))"
            ) { result in
                if case .success = result {
                    statusBanner = "Exported CSV spreadsheet."
                }
            }
            .fileImporter(isPresented: $importingJSON, allowedContentTypes: [.json]) { result in
                if case .success(let url) = result {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url),
                       let count = try? store.importJSONBackup(data: data, replaceExisting: replaceOnImport) {
                        statusBanner = replaceOnImport
                            ? "Restored \(count) workouts."
                            : "Merged \(count) new workouts."
                    } else {
                        statusBanner = "Could not decode JSON file."
                    }
                }
            }
            .sheet(isPresented: $showingNewExercise) {
                NewExerciseSheet(initialName: "") { created in
                    statusBanner = "Added \(created.name)."
                }
            }
            .sheet(isPresented: $showingPasteNotesSheet) {
                PasteNotesWorkoutSheet { count in
                    statusBanner = "Imported \(count) exercises."
                }
            }
            .confirmationDialog(
                "Reset database back to the original 460-workout seed?",
                isPresented: $showingResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("Reset to Seed Data", role: .destructive) {
                    store.resetToBundledSeed()
                    statusBanner = "Reset to 2023–2026 seed data."
                }
            }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .kerning(0.8)
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 16)
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }

    private func ledgerStatRow(label: String, value: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(value)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            Rectangle().fill(Theme.border).frame(height: 1).padding(.leading, 16)
        }
    }

    private func actionRow(_ title: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack {
                    Text(title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Rectangle().fill(Theme.border).frame(height: 1).padding(.leading, 16)
        }
    }
}

struct PasteNotesWorkoutSheet: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var onImported: (Int) -> Void

    @State private var date = Date()
    @State private var rawText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Date") {
                    DatePicker("Workout Date", selection: $date, displayedComponents: .date)
                }

                Section {
                    TextEditor(text: $rawText)
                        .frame(minHeight: 150)
                        .font(.system(size: 14, design: .monospaced))
                } header: {
                    Text("Lines")
                } footer: {
                    Text("Bb bench press 75 x 1.5 (try 80)\nLat pulldown 70 x 1")
                }
            }
            .navigationTitle("Paste Notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        let lines = rawText
                            .components(separatedBy: .newlines)
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        let parsed = lines.compactMap { QuickLineParser.parse(line: $0, catalog: store.exercises) }
                        guard !parsed.isEmpty else { return }
                        for e in parsed {
                            store.logExerciseEntry(e, on: date)
                        }
                        onImported(parsed.count)
                        dismiss()
                    }
                    .disabled(rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .fontWeight(.bold)
                }
            }
        }
    }
}
