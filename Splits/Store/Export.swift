import Foundation

/// Everything Splits has stored, as plain files you can open anywhere: CSV for spreadsheets, JSON for code.
/// SI units with the unit in each column name, local times as the watch recorded them.
enum Export {
    enum Format: String, CaseIterable, Identifiable {
        case csv = "CSV", json = "JSON"
        var id: String { rawValue }
        var ext: String { rawValue.lowercased() }
    }

    enum Value: Equatable {
        case text(String), number(Double), int(Int), bool(Bool), none

        init(_ v: String?) { self = v.map { .text($0) } ?? .none }
        init(_ v: Double?) { self = v.map { .number($0) } ?? .none }
        init(_ v: Int?) { self = v.map { .int($0) } ?? .none }

        var csv: String {
            switch self {
            case .text(let s):
                guard s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return s }
                return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            case .number(let d): return Export.number(d)
            case .int(let i): return String(i)
            case .bool(let b): return b ? "true" : "false"
            case .none: return ""
            }
        }

        var json: Any {
            switch self {
            case .text(let s): s
            case .number(let d): d.isFinite ? (Double(Export.number(d)) ?? d) : NSNull()
            case .int(let i): i
            case .bool(let b): b
            case .none: NSNull()
            }
        }
    }

    struct Table {
        let name: String
        let columns: [String]
        let rows: [[Value]]

        var csv: String {
            ([columns.joined(separator: ",")] + rows.map { $0.map(\.csv).joined(separator: ",") })
                .joined(separator: "\r\n") + "\r\n"
        }

        func json() throws -> Data {
            let objects = rows.map { row in
                Dictionary(uniqueKeysWithValues: zip(columns, row.map(\.json)))
            }
            return try JSONSerialization.data(withJSONObject: objects, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        }

        func data(_ format: Format) throws -> Data {
            format == .csv ? Data(csv.utf8) : try json()
        }
    }

    /// Up to 3 decimals, no grouping, a dot for the decimal point, whatever the Mac's language.
    static func number(_ d: Double) -> String {
        guard d.isFinite else { return "" }
        let rounded = (d * 1000).rounded() / 1000
        if rounded == rounded.rounded(), abs(rounded) < 1e15 { return String(Int64(rounded)) }
        return String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), rounded)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
    }

    private static let localTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()

    static func time(_ date: Date?) -> Value { date.map { .text(localTime.string(from: $0)) } ?? .none }

    // MARK: Tables

    static func activities(_ list: [Activity]) -> Table {
        let columns = [
            "id", "start_local", "name", "type", "sport", "distance_m", "duration_s", "moving_time_s", "active_time_s",
            "elevation_gain_m", "avg_hr_bpm", "max_hr_bpm", "calories_kcal", "avg_speed_mps", "avg_pace_s_per_km",
            "avg_power_w", "aerobic_effect", "anaerobic_effect", "training_load", "avg_cadence_spm", "steps", "laps",
            "hr_zone1_s", "hr_zone2_s", "hr_zone3_s", "hr_zone4_s", "hr_zone5_s", "min_temp_c", "max_temp_c",
            "start_lat", "start_lon", "personal_record", "favorite", "coach_note",
        ]
        let rows = list.sorted { $0.start < $1.start }.map { a -> [Value] in
            let zone = { (i: Int) in a.hrZones.count == 5 ? Value(a.hrZones[i]) : .none }
            return [
                .text(String(a.garminId)), time(a.start), .text(a.name), .text(a.typeKey), .text(a.sport.rawValue),
                .number(a.distance), .number(a.duration), .number(a.movingDuration), .number(a.activeSeconds),
                .number(a.elevationGain), Value(a.averageHR), Value(a.maxHR), Value(a.calories), Value(a.averageSpeed),
                a.sport.isDistanceSport ? Value(a.paceSecondsPerKm) : .none,
                Value(a.averagePower), Value(a.aerobicEffect), Value(a.anaerobicEffect), Value(a.trainingLoad),
                Value(a.cadence), Value(a.steps), Value(a.laps),
                zone(0), zone(1), zone(2), zone(3), zone(4), Value(a.minTemperature), Value(a.maxTemperature),
                Value(a.startLatitude), Value(a.startLongitude), .bool(a.isPR), .bool(a.isFavorite), Value(a.coachNote),
            ]
        }
        return Table(name: "activities", columns: columns, rows: rows)
    }

    static func days(_ list: [Day]) -> Table {
        let columns = [
            "date", "steps", "step_goal", "resting_hr_bpm", "stress_avg", "energy_high", "energy_low", "energy_charged",
            "energy_drained", "active_calories_kcal", "intensity_moderate_min", "intensity_vigorous_min",
            "respiration_avg_brpm", "sleep_start_local", "sleep_end_local", "sleep_s", "deep_s", "light_s", "rem_s",
            "awake_s", "awake_count", "sleep_score", "sleep_quality", "sleep_need_min", "sleep_need_usual_min",
            "sleep_respiration_brpm", "sleep_stress", "hrv_last_night_ms", "hrv_weekly_ms", "hrv_status",
            "hrv_balanced_low_ms", "hrv_balanced_high_ms",
        ]
        let rows = list.sorted { $0.date < $1.date }.map { d -> [Value] in
            [
                .text(d.date), Value(d.steps), Value(d.stepGoal), Value(d.restingHR), Value(d.stressAvg),
                Value(d.bodyBatteryHigh), Value(d.bodyBatteryLow), Value(d.bodyBatteryCharged), Value(d.bodyBatteryDrained),
                Value(d.activeCalories), Value(d.intensityModerate), Value(d.intensityVigorous), Value(d.respiration),
                time(d.sleepStart), time(d.sleepEnd), Value(d.sleepSeconds), Value(d.deepSeconds), Value(d.lightSeconds),
                Value(d.remSeconds), Value(d.awakeSeconds), Value(d.awakeCount), Value(d.sleepScore), Value(d.sleepQuality),
                Value(d.sleepNeedMinutes), Value(d.sleepNeedBaseline), Value(d.sleepRespiration), Value(d.sleepStress),
                Value(d.hrvLastNight), Value(d.hrvWeekly), Value(d.hrvStatus), Value(d.hrvBalancedLow), Value(d.hrvBalancedHigh),
            ]
        }
        return Table(name: "days", columns: columns, rows: rows)
    }

    /// The fastest 1 km, 5 km, 10 km, half and marathon inside each outdoor run (the Records page's data).
    static func bests(_ bests: [Int64: [String: Double]], activities: [Activity]) -> Table {
        let byID = Dictionary(activities.map { ($0.garminId, $0) }, uniquingKeysWith: { a, _ in a })
        var rows: [(Date, Int, [Value])] = []
        for (id, times) in bests {
            guard let a = byID[id] else { continue }
            for (i, d) in Records.distances.enumerated() {
                guard let seconds = times[d.label] else { continue }
                rows.append((a.start, i, [.text(String(id)), time(a.start), .text(a.name), .text(d.label), .number(d.metres),
                                          .number(seconds), .number(seconds / (d.metres / 1000))]))
            }
        }
        return Table(name: "best_efforts",
                     columns: ["activity_id", "start_local", "name", "distance", "distance_m", "time_s", "pace_s_per_km"],
                     rows: rows.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2))
    }

    // MARK: Writing

    /// Writes the tables into a new folder inside `parent` ("Splits export 2026-12-01", numbered if it exists)
    /// and returns it.
    static func write(_ tables: [Table], format: Format, into parent: URL, date: Date = Date()) throws -> URL {
        let fm = FileManager.default
        let base = "Splits export \(GarminDate.string(date))"
        var folder = parent.appendingPathComponent(base, isDirectory: true)
        var n = 2
        while fm.fileExists(atPath: folder.path) {
            folder = parent.appendingPathComponent("\(base) \(n)", isDirectory: true)
            n += 1
        }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        for table in tables {
            try table.data(format).write(to: folder.appendingPathComponent("\(table.name).\(format.ext)"), options: .atomic)
        }
        return folder
    }
}
