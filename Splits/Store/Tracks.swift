import AppKit
import CoreLocation
import Foundation

/// Activity files, downloaded once (when an activity is opened, its run is looked through for records, or
/// "Download All" is used) and kept on this Mac, where Settings › Your data shows them in Finder.
actor Tracks {
    static let shared = Tracks()

    private let client: GarminClient
    /// Application Support/Activities: each activity's original file, named by its id, plus its details as JSON.
    nonisolated let folder: URL
    private var memory: [Int64: Track] = [:]

    init(client: GarminClient = .shared,
         folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Activities", isDirectory: true)) {
        self.client = client
        self.folder = folder
    }

    /// Files are named "<id>.fit", ".tcx" or ".gpx" after what's inside. Before 0.2 every file was saved as .fit.
    private static let extensions = ["fit", "tcx", "gpx"]

    private func savedFile(_ id: Int64) -> URL? {
        Self.extensions.lazy.map { self.folder.appendingPathComponent("\(id).\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The activities with a file on this Mac.
    func savedIDs() -> Set<Int64> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return Set(names.compactMap { name in
            let parts = name.split(separator: ".")
            return parts.count == 2 && Self.extensions.contains(String(parts[1])) ? Int64(parts[0]) : nil
        })
    }

    /// Bytes taken by the activity files.
    func size() -> Int64 {
        let names = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return names.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    /// The activity's track, from its saved file or downloaded (and then saved, unless `save` is false).
    /// `remember: false` doesn't hold it in memory, for going through many at once.
    func track(for id: Int64, save: Bool = true, remember: Bool = true) async throws -> Track {
        if let cached = memory[id] { return cached }
        if let file = savedFile(id), let saved = try? Data(contentsOf: file) {
            if let track = try? ActivityFile.decode(saved) {
                if remember { memory[id] = track }
                return track
            }
            // 0.1 saved an empty file when the download had no FIT in it. Drop it and download again.
            try? FileManager.default.removeItem(at: file)
        }
        let data = try ActivityFile.unpack(try await client.activityFile(id))
        let track = try ActivityFile.decode(data)
        // Only a file that could be read is kept, so a bad download is tried again next time.
        if save {
            let ext = switch ActivityFile.format(of: data) { case .tcx: "tcx"; case .gpx: "gpx"; default: "fit" }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appendingPathComponent("\(id).\(ext)"), options: .atomic)
        }
        if remember { memory[id] = track }
        return track
    }

    private var details: [Int64: ActivityDetailDTO] = [:]
    private var zones: [HeartRateZonesDTO]?

    /// The activity's extra numbers (stamina, sweat, Body Battery impact, running dynamics). Cached on disk.
    func detail(for id: Int64) async throws -> ActivityDetailDTO {
        if let cached = details[id] { return cached }
        let file = folder.appendingPathComponent("\(id).json")
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(ActivityDetailDTO.self, from: data) {
            details[id] = saved
            return saved
        }
        let detail: ActivityDetailDTO = try await client.get("/activity-service/activity/\(id)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(detail).write(to: file, options: .atomic)
        details[id] = detail
        return detail
    }

    /// The user's heart rate zones for a sport, falling back to their default zones. Fetched once per launch.
    func zones(for sport: Sport) async -> [Int] {
        if zones == nil { zones = try? await client.get("/biometric-service/heartRateZones/v2") }
        let key = sport == .run ? "RUNNING" : sport == .ride ? "CYCLING" : sport == .swim ? "SWIMMING" : "DEFAULT"
        let all = zones ?? []
        let match = all.first { $0.sport == key } ?? all.first { $0.sport == "DEFAULT" }
        return match?.floors.count == 5 ? match!.floors : []
    }

    func removeAll() {
        memory = [:]
        try? FileManager.default.removeItem(at: folder)
    }

    /// Forgets these activities: their files, their details and what's held in memory.
    func remove(_ ids: Set<Int64>) {
        for id in ids {
            memory[id] = nil
            details[id] = nil
            for ext in Self.extensions + ["json"] {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent("\(id).\(ext)"))
            }
        }
    }
}

/// What the activity screen shows, worked out from a track.
struct TrackAnalysis {
    struct Sample: Identifiable {
        let id: Int
        let km: Double
        let time: Double  // s since start
        let heartRate: Double?
        let speed: Double?
        let altitude: Double?
        let power: Double?
        let cadence: Double?
        let coordinate: CLLocationCoordinate2D?
    }

    struct Split: Identifiable {
        let id: Int        // 1-based km (or mile)
        let length: Double // m; the last one can be shorter
        let seconds: Double
        let averageHR: Double?
        let climb: Double
    }

    struct Best: Identifiable {
        let id: String
        let distance: Double
        let seconds: Double
    }

    let samples: [Sample]
    let route: [CLLocationCoordinate2D]
    let splits: [Split]
    let bests: [Best]
    /// The watch's own laps: auto laps every km, or the parts of a structured workout.
    let laps: [Lap]

    /// A gap between records longer than this is a pause.
    static let pauseGap: TimeInterval = 15

    /// `splitLength`: 1000 m, or 1609.344 m for miles.
    init(_ track: Track, splitLength: Double = 1000, maxSamples: Int = 240) {
        let points = track.points
        laps = track.laps
        let start = points.first?.time ?? Date()
        // Timer time: the watch stops recording while paused (lights, a coffee), so a long gap between two
        // records is a pause and doesn't count. Splits and best efforts use this, like the watch's own laps.
        var active = [Double](repeating: 0, count: points.count)
        for i in points.indices.dropFirst() {
            let gap = points[i].time.timeIntervalSince(points[i - 1].time)
            active[i] = active[i - 1] + (gap > Self.pauseGap ? 0 : max(gap, 0))
        }

        // Charts: at most `maxSamples` points (more only costs drawing time). Each one averages heart rate,
        // speed, cadence and power over its stretch, which also smooths out GPS jitter.
        let step = max(points.count / maxSamples, 1)
        var samples: [Sample] = []
        func mean(_ values: [Double?]) -> Double? {
            let v = values.compactMap { $0 }
            return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        }
        for i in stride(from: 0, to: points.count, by: step) {
            let p = points[i]
            let bucket = points[i..<min(i + step, points.count)]
            samples.append(Sample(id: i, km: (p.distance ?? 0) / 1000, time: active[i],
                                  heartRate: mean(bucket.map(\.heartRate)), speed: mean(bucket.map(\.speed)),
                                  altitude: p.altitude, power: mean(bucket.map(\.power)),
                                  cadence: mean(bucket.map(\.cadence)), coordinate: p.coordinate))
        }
        self.samples = samples

        // Map: every few metres is plenty.
        let fixes = points.compactMap(\.coordinate)
        let routeStep = max(fixes.count / 2500, 1)
        route = stride(from: 0, to: fixes.count, by: routeStep).map { fixes[$0] }

        // Splits from the distance stream, timed with timer time.
        var splits: [Split] = []
        var splitStart = points.indices.first
        var hrSum = 0.0, hrCount = 0.0, climb = 0.0
        var previousAltitude = points.first?.altitude
        for i in points.indices {
            let p = points[i]
            if let hr = p.heartRate { hrSum += hr; hrCount += 1 }
            if let a = p.altitude, let prev = previousAltitude, a > prev { climb += a - prev }
            previousAltitude = p.altitude ?? previousAltitude
            guard let d = p.distance, let s = splitStart, let sd = points[s].distance else { continue }
            if d - sd >= splitLength {
                splits.append(Split(id: splits.count + 1, length: d - sd, seconds: active[i] - active[s],
                                    averageHR: hrCount > 0 ? hrSum / hrCount : nil, climb: climb))
                splitStart = i
                hrSum = 0; hrCount = 0; climb = 0
            }
        }
        if let s = splitStart, let sd = points[s].distance, let lastIndex = points.indices.last,
           let ld = points[lastIndex].distance, ld - sd > splitLength * 0.1 {
            splits.append(Split(id: splits.count + 1, length: ld - sd, seconds: active[lastIndex] - active[s],
                                averageHR: hrCount > 0 ? hrSum / hrCount : nil, climb: climb))
        }
        self.splits = splits

        // Fastest stretches, with a two-pointer window over the distance stream.
        let stream = points.indices.compactMap { i in points[i].distance.map { (d: $0, t: active[i]) } }
        var bests: [Best] = []
        for (label, target) in [("1 km", 1000.0), ("5 km", 5000.0), ("10 km", 10_000.0), ("Half", 21_097.5), ("Marathon", 42_195.0)] {
            guard let total = stream.last?.d, total >= target else { continue }
            var fastest = Double.infinity
            var j = 0
            for i in stream.indices {
                while j < stream.count && stream[j].d - stream[i].d < target { j += 1 }
                if j == stream.count { break }
                fastest = min(fastest, stream[j].t - stream[i].t)
            }
            if fastest.isFinite { bests.append(Best(id: label, distance: target, seconds: fastest)) }
        }
        self.bests = bests
    }
}

/// Downloads the files of every activity that doesn't have one yet, one at a time, so the activity folder
/// holds all of them. Activities without a recorded file (entered by hand) are remembered and skipped.
@MainActor @Observable
final class ActivityFiles {
    static let shared = ActivityFiles()
    private static let noFileKey = "activitiesWithoutFile"

    private(set) var running = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var failed = 0
    private(set) var bytes: Int64 = 0
    /// Why it stopped early (the server's limit), shown under the buttons.
    private(set) var stopped: String?
    private var task: Task<Void, Never>?

    private var withoutFile: Set<Int64> {
        get { Set((UserDefaults.standard.array(forKey: Self.noFileKey) as? [NSNumber] ?? []).map(\.int64Value)) }
        set { UserDefaults.standard.set(newValue.map { NSNumber(value: $0) }, forKey: Self.noFileKey) }
    }

    func count(_ ids: [Int64]) async {
        let have = await Tracks.shared.savedIDs().union(withoutFile)
        total = ids.count
        done = ids.filter { have.contains($0) }.count
        bytes = await Tracks.shared.size()
    }

    func start(_ ids: [Int64]) {
        guard !running else { return }
        running = true
        failed = 0
        stopped = nil
        task = Task {
            let have = await Tracks.shared.savedIDs().union(withoutFile)
            let todo = ids.filter { !have.contains($0) }
            total = ids.count
            done = ids.count - todo.count
            for (i, id) in todo.enumerated() {
                if Task.isCancelled { break }
                do {
                    _ = try await Tracks.shared.track(for: id, remember: false)
                } catch ActivityFile.Failure.noFile {
                    withoutFile.insert(id)
                } catch let error as GarminError {
                    switch error {
                    case .rateLimited, .tokenLimit:
                        // Going on would only make it worse. What's downloaded is kept; Download All carries on later.
                        stopped = error.localizedDescription
                        bytes = await Tracks.shared.size()
                        running = false
                        return
                    default: failed += 1
                    }
                } catch {
                    failed += 1
                }
                done += 1
                if i % 20 == 19 { bytes = await Tracks.shared.size() }
            }
            bytes = await Tracks.shared.size()
            running = false
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        running = false
    }

    func forget() {
        stop()
        UserDefaults.standard.removeObject(forKey: Self.noFileKey)
        done = 0
        bytes = 0
    }

    /// Opens the activity folder in Finder.
    static func show() {
        let folder = Tracks.shared.folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }
}
