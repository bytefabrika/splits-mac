import Foundation

/// One calendar year of sport, summed up: totals against the year before, each sport, month by month, habits,
/// the year's bests and the body's year. Pure, so it can be tested; places come from `Travels` separately.
struct YearReview {
    struct Totals {
        var activities = 0
        var activeDays = 0
        var distance = 0.0
        var seconds = 0.0
        var climb = 0.0
        var calories = 0.0

        init(_ list: [Activity], calendar: Calendar = .current) {
            activities = list.count
            activeDays = Set(list.map { calendar.startOfDay(for: $0.start) }).count
            for a in list {
                if a.hasDistance { distance += a.distance }
                seconds += a.activeSeconds
                if !Sport.isIndoor(a.typeKey) { climb += a.elevationGain }
                calories += a.calories ?? 0
            }
        }
    }

    struct SportLine: Identifiable {
        let sport: Sport
        let count: Int
        let distance: Double
        let seconds: Double
        /// The longest by distance for distance sports, by time otherwise.
        let longest: Activity?
        var id: Sport { sport }
    }

    struct MonthSport: Identifiable {
        let month: Int  // 1...12
        let sport: Sport
        let hours: Double
        var id: String { "\(month)-\(sport.rawValue)" }
    }

    /// The year's fastest effort at one distance, and whether it beat every year before.
    struct Best: Identifiable {
        let label: String
        let seconds: Double
        let activity: Activity
        /// The best from all earlier years; nil when this is the first time at this distance.
        let before: Double?
        var isRecord: Bool { before.map { seconds < $0 } ?? true }
        var id: String { label }
    }

    enum TimeOfDay: String, CaseIterable {
        case early = "early morning", morning = "morning", afternoon = "afternoon", evening = "evening", night = "night"

        init(hour: Int) {
            switch hour {
            case ..<7: self = .early
            case ..<12: self = .morning
            case ..<17: self = .afternoon
            case ..<21: self = .evening
            default: self = .night
            }
        }
    }

    struct Body {
        var sleep: Int?
        var hrv: Int?
        /// Average resting heart rate over the first and the last 30 days with a reading.
        var restingStart: Int?
        var restingEnd: Int?
        var steps = 0
        var stepDays = 0
        var sleepNights = 0
        var sleepTotal = 0
        var bestSleepScore: Int?
        var bestSleepDate: Date?
        var isEmpty: Bool { sleep == nil && hrv == nil && restingStart == nil && steps == 0 }
    }

    let year: Int
    /// The last moment counted: the end of the year, or now while the year is still going.
    let end: Date
    let isComplete: Bool
    let activities: [Activity]
    let totals: Totals
    /// The same stretch of the year before (to the same date while this year is still going).
    let previous: Totals
    let sports: [SportLine]
    let months: [MonthSport]
    let busiestMonth: Int?
    let streaks: Streaks
    /// Weekday number (1 = Sunday, as `Calendar` counts) with the most activities, and how many.
    let favouriteWeekday: (day: Int, count: Int)?
    let timeOfDay: (time: TimeOfDay, share: Double)?
    let earliest: Activity?
    let bests: [Best]
    let body: Body

    init(year: Int, activities all: [Activity], days: [Day], bests: [Int64: [String: Double]] = [:],
         now: Date = Date(), calendar: Calendar = .current) {
        self.year = year
        let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        let yearEnd = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1))!
        let end = min(yearEnd, now)
        self.end = end
        isComplete = now >= yearEnd
        let list = all.filter { $0.start >= start && $0.start < end }.sorted { $0.start < $1.start }
        activities = list
        totals = Totals(list, calendar: calendar)
        let previousStart = calendar.date(byAdding: .year, value: -1, to: start)!
        let previousEnd = calendar.date(byAdding: .year, value: -1, to: end)!
        previous = Totals(all.filter { $0.start >= previousStart && $0.start < previousEnd }, calendar: calendar)

        var lines: [SportLine] = []
        for (sport, items) in Dictionary(grouping: list, by: \.sport) {
            var distance = 0.0, seconds = 0.0
            for a in items {
                if a.hasDistance { distance += a.distance }
                seconds += a.activeSeconds
            }
            let longest: Activity? = sport.isDistanceSport
                ? items.max { $0.distance < $1.distance }
                : items.max { $0.activeSeconds < $1.activeSeconds }
            lines.append(SportLine(sport: sport, count: items.count, distance: distance, seconds: seconds, longest: longest))
        }
        sports = lines.sorted { $0.seconds > $1.seconds }

        // Month by month, the five sports with the most time and the rest together as Other.
        let top = Set(sports.prefix(5).map(\.sport))
        var hours: [String: MonthSport] = [:]
        for a in list {
            let month = calendar.component(.month, from: a.start)
            let sport = top.contains(a.sport) ? a.sport : .other
            let id = "\(month)-\(sport.rawValue)"
            hours[id] = MonthSport(month: month, sport: sport, hours: (hours[id]?.hours ?? 0) + a.activeSeconds / 3600)
        }
        months = hours.values.sorted { ($0.month, $0.sport.rawValue) < ($1.month, $1.sport.rawValue) }
        busiestMonth = Dictionary(grouping: months, by: \.month).mapValues { $0.reduce(0) { $0 + $1.hours } }
            .max { $0.value < $1.value }?.key

        streaks = Streaks(dates: list.map(\.start), today: end.addingTimeInterval(-1), calendar: calendar)
        favouriteWeekday = Dictionary(grouping: list) { calendar.component(.weekday, from: $0.start) }
            .map { (day: $0.key, count: $0.value.count) }
            .max { ($0.count, -$0.day) < ($1.count, -$1.day) }
        let times = Dictionary(grouping: list) { TimeOfDay(hour: calendar.component(.hour, from: $0.start)) }
        timeOfDay = times.max { $0.value.count < $1.value.count }.map { (time: $0.key, share: Double($0.value.count) / Double(list.count)) }
        // The earliest start of the day, among activities that count (a few minutes' walk at 5 isn't one).
        earliest = list.filter { $0.activeSeconds >= 15 * 60 }
            .min { Self.minuteOfDay($0.start, calendar) < Self.minuteOfDay($1.start, calendar) }

        // Bests: each distance's fastest this year, against the fastest from every year before.
        let byID = Dictionary(all.map { ($0.garminId, $0) }, uniquingKeysWith: { a, _ in a })
        var found: [Best] = []
        for (label, _) in Records.distances {
            var best: (Double, Activity)?
            var before: Double?
            for (id, times) in bests {
                guard let seconds = times[label], let a = byID[id] else { continue }
                if a.start < start {
                    before = min(before ?? .infinity, seconds)
                } else if a.start < end, seconds < (best?.0 ?? .infinity) {
                    best = (seconds, a)
                }
            }
            if let best { found.append(Best(label: label, seconds: best.0, activity: best.1, before: before)) }
        }
        self.bests = found

        // The body's year.
        let startKey = GarminDate.string(start), endKey = GarminDate.string(end)
        let yearDays = days.filter { $0.date >= startKey && $0.date <= endKey }.sorted { $0.date < $1.date }
        var body = Body()
        let nights = yearDays.compactMap(\.sleepSeconds)
        body.sleep = Self.average(nights)
        body.sleepNights = nights.count
        body.sleepTotal = nights.reduce(0, +)
        body.hrv = Self.average(yearDays.compactMap(\.hrvLastNight))
        let resting = yearDays.compactMap(\.restingHR)
        if resting.count >= 60 {
            body.restingStart = Self.average(Array(resting.prefix(30)))
            body.restingEnd = Self.average(Array(resting.suffix(30)))
        }
        let steps = yearDays.compactMap(\.steps).filter { $0 > 0 }
        body.steps = steps.reduce(0, +)
        body.stepDays = steps.count
        if let night = yearDays.filter({ $0.sleepScore != nil }).max(by: { $0.sleepScore! < $1.sleepScore! }) {
            body.bestSleepScore = night.sleepScore
            body.bestSleepDate = night.day
        }
        self.body = body
    }

    /// Years with at least one activity, newest first.
    static func years(_ activities: [Activity], calendar: Calendar = .current) -> [Int] {
        Set(activities.map { calendar.component(.year, from: $0.start) }).sorted(by: >)
    }

    /// Change against the year before, in whole percent; nil when there's nothing to compare with.
    static func change(_ now: Double, _ before: Double) -> Int? {
        before > 0 ? Int(((now / before - 1) * 100).rounded()) : nil
    }

    static func minuteOfDay(_ date: Date, _ calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private static func average(_ values: [Int]) -> Int? {
        values.isEmpty ? nil : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
    }
}

// MARK: Story facts

extension YearReview {
    func line(_ sport: Sport) -> SportLine? { sports.first { $0.sport == sport } }

    /// Heartbeats while training: average heart rate × minutes, over activities that recorded both.
    var heartbeats: Double {
        activities.reduce(0) { $0 + ($1.averageHR ?? 0) * $1.activeSeconds / 60 }
    }

    var maxHR: Int? { activities.compactMap(\.maxHR).max().map { Int($0) } }

    /// The biggest effect on aerobic fitness the watch gave any activity.
    var hardest: Activity? {
        activities.filter { ($0.aerobicEffect ?? 0) > 0 }.max { ($0.aerobicEffect ?? 0) < ($1.aerobicEffect ?? 0) }
    }

    /// Coldest and hottest the watch logged outdoors, °C. It's on the wrist, so it's "felt like".
    var temperatures: (min: Double, max: Double)? {
        let outdoor = activities.filter { !Sport.isIndoor($0.typeKey) }
        guard let low = outdoor.compactMap(\.minTemperature).min(), let high = outdoor.compactMap(\.maxTemperature).max(),
              high - low >= 1 else { return nil }
        return (low, high)
    }

    var runs: [Activity] { activities.filter { $0.sport == .run } }
    var halfMarathons: Int { runs.filter { $0.distance >= 21_000 && $0.distance < 42_000 }.count }
    var marathons: Int { runs.filter { $0.distance >= 42_000 }.count }

    /// The best average pace over an outdoor run of 5 km or more.
    var fastestRun: Activity? {
        runs.filter { $0.distance >= 5000 && !Sport.isIndoor($0.typeKey) && $0.paceSecondsPerKm != nil }
            .min { $0.paceSecondsPerKm! < $1.paceSecondsPerKm! }
    }

    var favourites: Int { activities.filter(\.isFavorite).count }
    var typeCount: Int { Set(activities.map(\.typeKey)).count }

    /// Activity types without a slide of their own (anything but running, cycling, swimming and racket sports),
    /// most first.
    var otherTypes: [(name: String, count: Int)] {
        let own: Set<Sport> = [.run, .ride, .swim, .racket]
        return Dictionary(grouping: activities.filter { !own.contains($0.sport) }) { Format.title($0.typeKey) }
            .map { (name: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }
    }

    /// The bests that beat every year before (or were the first at that distance).
    var records: [Best] { bests.filter(\.isRecord) }
}
