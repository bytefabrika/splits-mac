import AppKit
import SwiftData
import SwiftUI

/// File › Export Data…: pick what and in which format, then a folder; the files go in a new folder there.
struct ExportSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("exportFormat") private var format: Export.Format = .csv
    @AppStorage("exportActivities") private var activities = true
    @AppStorage("exportDays") private var days = true
    @AppStorage("exportBests") private var bests = true
    @State private var counts: (activities: Int, days: Int) = (0, 0)
    @State private var working = false
    @State private var result: URL?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Export Your Data").font(.title2.weight(.semibold))
                Text("Everything Splits has downloaded, as files you can open in a spreadsheet or your own code. They're written to a folder you pick and go nowhere else.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Form {
                Section {
                    Toggle(isOn: $activities) {
                        Text("Activities")
                        Text("\(counts.activities.formatted()) activities: distance, time, heart rate, zones, effect, load, start point")
                    }
                    Toggle(isOn: $days) {
                        Text("Daily health")
                        Text("\(counts.days.formatted()) days: sleep and its stages, HRV, resting heart rate, energy, stress, steps")
                    }
                    Toggle(isOn: $bests) {
                        Text("Best efforts")
                        Text("Your fastest 1 km, 5 km, 10 km, half and marathon inside each run, from the Records page")
                    }
                }
                Section {
                    Picker("Format", selection: $format) {
                        ForEach(Export.Format.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(format == .csv
                         ? "One .csv file each, for Numbers, Excel or Google Sheets."
                         : "One .json file each: an array of objects, one per row.")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Units are in the column names (metres, seconds, bpm). Times are local, as your watch recorded them.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: 330)

            if let result {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Saved to “\(result.lastPathComponent)”").lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([result]) }
                }
                .font(.callout)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.callout)
            }

            HStack {
                Spacer()
                Button(result == nil ? "Cancel" : "Done") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Export…") { Task { await export() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(working || !(activities || days || bests))
            }
        }
        .padding(24)
        .frame(width: 520)
        .task {
            counts = ((try? context.fetchCount(FetchDescriptor<Activity>())) ?? 0, (try? context.fetchCount(FetchDescriptor<Day>())) ?? 0)
        }
    }

    private func export() async {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        panel.message = "Choose where to put the export. Splits makes a new folder inside it."
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let parent = panel.url else { return }
        working = true
        defer { working = false }
        error = nil
        let all = (try? context.fetch(FetchDescriptor<Activity>(sortBy: [SortDescriptor(\.start)]))) ?? []
        var tables: [Export.Table] = []
        if activities { tables.append(Export.activities(all)) }
        if days { tables.append(Export.days((try? context.fetch(FetchDescriptor<Day>(sortBy: [SortDescriptor(\.date)]))) ?? [])) }
        if bests { tables.append(Export.bests(await RecordStore.shared.all(), activities: all)) }
        do {
            result = try Export.write(tables, format: format, into: parent)
        } catch {
            self.error = "Couldn't write the files: \(error.localizedDescription)"
        }
    }
}
