import Charts
import SwiftData
import SwiftUI

/// Year in Sports: one calendar year looked back on. Totals against the year before, each sport, month by
/// month, habits, the year's bests and longest days out, where you went and what your body did. Shareable
/// as a picture.
struct YearView: View {
    @Query(sort: \Activity.start) private var activities: [Activity]
    @Query(sort: \Day.date) private var days: [Day]
    @Environment(\.format) private var format
    @State private var year: Int?
    @State private var loaded: (review: YearReview, place: Travels.Year?)?
    @State private var mode: Mode = .story
    /// Bumped to play the story from the start again.
    @State private var replay = 0
    @State private var sharing = false

    enum Mode: String, CaseIterable, Identifiable {
        case story = "Story", summary = "Summary"
        var id: String { rawValue }
    }

    private var years: [Int] { YearReview.years(activities) }
    private var shownYear: Int? { year ?? years.first }

    var body: some View {
        NavigationStack {
            Group {
                if activities.isEmpty {
                    ContentUnavailableView("No activities yet", systemImage: "calendar",
                                           description: Text("Your year shows here once your activities have synced."))
                } else if let loaded, loaded.review.year == shownYear {
                    switch mode {
                    case .story: story(loaded.review, loaded.place)
                    case .summary: summary(loaded.review, loaded.place)
                    }
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Year in Sports")
            .toolbar {
                ToolbarItemGroup(placement: .principal) {
                    Picker("Year", selection: Binding(get: { shownYear ?? 0 }, set: { year = $0; mode = .story; replay += 1 })) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                    .help("Which year to look back on")
                    .disabled(years.isEmpty)
                    Picker("View", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help("Watch the story, or see every number on one page")
                }
                ToolbarItem {
                    Button { sharing = true } label: { Label("Share", systemImage: "square.and.arrow.up") }
                        .disabled(loaded == nil)
                        .help("Share a picture of your year")
                }
            }
            .navigationDestination(for: Int64.self) { id in
                if let activity = activities.first(where: { $0.garminId == id }) { ActivityPage(activity: activity) }
            }
            .sheet(isPresented: $sharing) {
                if let loaded { YearShareSheet(review: loaded.review, countries: loaded.place?.countries.count ?? 0) }
            }
        }
        .task(id: "\(shownYear ?? 0)-\(activities.count)-\(days.count)") { await load() }
    }

    private func story(_ review: YearReview, _ place: Travels.Year?) -> some View {
        StoryPlayer(slides: YearSlides.make(review, place: place, format: format)) {
            YearEnding(review: review, countries: place?.countries.count ?? 0,
                       onReplay: { replay += 1 }, onSummary: { withAnimation { mode = .summary } })
        }
        .id("\(review.year)-\(replay)")
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func summary(_ review: YearReview, _ place: Travels.Year?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header(review)
                totals(review)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 20) {
                        months(review)
                        sports(review).frame(width: 360)
                    }
                    VStack(alignment: .leading, spacing: 28) {
                        months(review)
                        sports(review)
                    }
                }
                habits(review)
                if !review.bests.isEmpty { bests(review) }
                highlights(review)
                if let place, !place.countries.isEmpty { places(place) }
                if !review.body.isEmpty { bodyPanel(review.body) }
            }
            .padding(24)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
    }

    private func load() async {
        guard let shownYear else { return }
        let bests = await RecordStore.shared.all()
        let review = YearReview(year: shownYear, activities: activities, days: days, bests: bests)
        let points = activities.compactMap { a -> Travels.Point? in
            guard !Sport.isIndoor(a.typeKey), let lat = a.startLatitude, let lon = a.startLongitude, lat != 0 || lon != 0 else { return nil }
            return Travels.Point(id: a.garminId, start: a.start, lat: lat, lon: lon, distance: a.distance)
        }
        let travels = await Task.detached(priority: .userInitiated) { Travels(points: points) }.value
        // Both at once, so the story doesn't restart when the places come in.
        loaded = (review, travels.years.first { $0.year == shownYear })
    }

    // MARK: Header and totals

    private func header(_ r: YearReview) -> some View {
        let span = r.isComplete
            ? "1 January to 31 December"
            : "1 January to \(r.end.formatted(.dateTime.day().month(.wide))), and counting"
        return VStack(alignment: .leading, spacing: 4) {
            Text(String(r.year))
                .font(.system(size: 64, weight: .heavy, design: .rounded))
                .monospacedDigit()
            Text(summaryLine(r)).font(.title3).foregroundStyle(.primary)
            Text(span).font(.subheadline).foregroundStyle(.secondary)
            Button { replay += 1; withAnimation { mode = .story } } label: { Label("Watch the Story", systemImage: "play.fill") }
                .padding(.top, 8)
        }
        .padding(.horizontal, 4)
    }

    /// One plain sentence: the most-done sport and how often you went out.
    private func summaryLine(_ r: YearReview) -> String {
        guard let top = r.sports.first else { return "A quiet year." }
        let weeks = max(1, r.end.timeIntervalSince(Calendar.current.date(from: DateComponents(year: r.year, month: 1, day: 1))!) / (7 * 86_400))
        let perWeek = Double(r.totals.activities) / weeks
        let often = perWeek >= 1 ? "\(perWeek.formatted(.number.precision(.fractionLength(1)))) times a week" : "\(r.totals.activities) times"
        return "You were out \(often), most of all \(top.sport.label.lowercased())."
    }

    private func totals(_ r: YearReview) -> some View {
        let label = r.isComplete ? "\(r.year - 1)" : "this time last year"
        func note(_ now: Double, _ before: Double) -> String? {
            guard let c = YearReview.change(now, before) else { return before == 0 && now > 0 ? "None in \(label)" : nil }
            return c == 0 ? "Same as \(label)" : "\(c > 0 ? "+" : "")\(c)% on \(label)"
        }
        let t = r.totals, p = r.previous
        var metrics = [
            Metric(label: "Activities", symbol: "figure.mixed.cardio", tint: Sport.run.color, value: t.activities.formatted(),
                   note: note(Double(t.activities), Double(p.activities))),
            Metric(label: "Active days", symbol: "calendar", tint: .green, value: t.activeDays.formatted(),
                   note: note(Double(t.activeDays), Double(p.activeDays))),
            Metric(label: "Distance", symbol: "point.topleft.down.to.point.bottomright.curvepath", tint: Sport.ride.color,
                   value: format.distance(t.distance, decimals: 0), note: note(t.distance, p.distance)),
            Metric(label: "Time", symbol: "stopwatch", tint: Sport.swim.color, value: "\(Int((t.seconds / 3600).rounded())) h",
                   note: note(t.seconds, p.seconds)),
            Metric(label: "Climbed", symbol: "mountain.2", tint: Sport.hike.color, value: format.elevation(t.climb),
                   note: note(t.climb, p.climb)),
        ]
        if t.calories > 0 {
            metrics.append(Metric(label: "Burned", symbol: "flame", tint: .orange, value: "\(Int(t.calories).formatted()) kcal",
                                  note: note(t.calories, p.calories)))
        }
        return Panel(title: "The year in numbers", subtitle: r.isComplete ? "Against \(r.year - 1)" : "Against the same days of \(r.year - 1)") {
            MetricRow(metrics: metrics)
        }
    }

    // MARK: Sports and months

    private func sports(_ r: YearReview) -> some View {
        let total = max(r.totals.seconds, 1)
        return Panel(title: "Your sports", subtitle: "By time") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(r.sports.prefix(7)) { line in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Image(systemName: line.sport.symbol).foregroundStyle(line.sport.color).frame(width: 20)
                            Text(line.sport.label).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(detail(line)).font(.callout.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                        }
                        GeometryReader { g in
                            Capsule().fill(line.sport.color.opacity(0.85))
                                .frame(width: max(4, g.size.width * line.seconds / total))
                        }
                        .frame(height: 5)
                        .padding(.leading, 28)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func detail(_ line: YearReview.SportLine) -> String {
        let hours = "\(Int((line.seconds / 3600).rounded())) h"
        let times = "\(line.count)×"
        return line.sport.isDistanceSport && line.distance > 0
            ? "\(times) · \(format.distance(line.distance, decimals: 0)) · \(hours)"
            : "\(times) · \(hours)"
    }

    private func months(_ r: YearReview) -> some View {
        let names = Calendar.current.shortMonthSymbols
        let sportsShown = Array(Set(r.months.map(\.sport))).sorted { a, b in
            (r.sports.firstIndex { $0.sport == a } ?? 99) < (r.sports.firstIndex { $0.sport == b } ?? 99)
        }
        let busiest = r.busiestMonth.map { Calendar.current.monthSymbols[$0 - 1] }
        return ChartCard(title: "Month by month", subtitle: busiest.map { "Hours a month. Busiest: \($0)" } ?? "Hours a month") {
            Chart(r.months) { m in
                BarMark(x: .value("Month", names[m.month - 1]), y: .value("Hours", m.hours))
                    .foregroundStyle(by: .value("Sport", m.sport.label))
            }
            .chartXScale(domain: names)
            .chartForegroundStyleScale(domain: sportsShown.map(\.label), range: sportsShown.map(\.color))
        }
    }

    // MARK: Habits

    private func habits(_ r: YearReview) -> some View {
        let calendar = Calendar.current
        var metrics = [
            Metric(label: "Longest streak", symbol: "flame", tint: .orange,
                   value: "\(r.streaks.longestDays) \(r.streaks.longestDays == 1 ? "day" : "days")",
                   note: r.streaks.longestDaysEnd.map { "Days in a row, to \($0.formatted(.dateTime.day().month(.abbreviated)))" }),
            Metric(label: "Busiest week", symbol: "star", tint: .yellow, value: "\(r.streaks.bestWeek) activities",
                   note: r.streaks.longestWeeks > 1 ? "\(r.streaks.longestWeeks) weeks in a row with 3 or more" : nil),
        ]
        if let fav = r.favouriteWeekday {
            metrics.append(Metric(label: "Favourite day", symbol: "calendar.day.timeline.left", tint: .blue,
                                  value: calendar.weekdaySymbols[fav.day - 1], note: "\(fav.count) activities"))
        }
        if let time = r.timeOfDay {
            metrics.append(Metric(label: "Usually out", symbol: time.time == .evening || time.time == .night ? "moon.stars" : "sunrise",
                                  tint: .indigo, value: "In the \(time.time.rawValue)", note: "\(Int((time.share * 100).rounded()))% of your activities"))
        }
        if let early = r.earliest {
            metrics.append(Metric(label: "Earliest start", symbol: "alarm", tint: .pink,
                                  value: early.start.formatted(date: .omitted, time: .shortened),
                                  note: "\(name(early)), \(early.start.formatted(.dateTime.day().month(.abbreviated)))"))
        }
        return Panel(title: "Habits") { MetricRow(metrics: metrics) }
    }

    // MARK: Bests and highlights

    private func bests(_ r: YearReview) -> some View {
        Panel(title: "Fastest this year", subtitle: "Inside your outdoor runs. A trophy means faster than any year before.") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                ForEach(r.bests) { best in
                    NavigationLink(value: best.activity.garminId) {
                        BestCell(best: best)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func highlights(_ r: YearReview) -> some View {
        let list = r.activities
        let outdoor = list.filter { !Sport.isIndoor($0.typeKey) }
        let runs = list.filter { $0.sport == .run }
        let rides = list.filter { $0.sport == .ride }
        let swims = list.filter { $0.sport == .swim }
        let walks = list.filter { $0.sport == .walk || $0.sport == .hike }
        var items: [(String, String, Activity?)] = []
        if let a = runs.max(by: { $0.distance < $1.distance }), a.distance > 0 { items.append(("Longest run", format.distance(a.distance), a)) }
        if let a = rides.max(by: { $0.distance < $1.distance }), a.distance > 0 { items.append(("Longest ride", format.distance(a.distance), a)) }
        if let a = swims.max(by: { $0.distance < $1.distance }), a.distance > 0 { items.append(("Longest swim", "\(Int(a.distance).formatted()) m", a)) }
        if let a = walks.max(by: { $0.distance < $1.distance }), a.distance > 0 { items.append(("Longest walk or hike", format.distance(a.distance), a)) }
        if let a = outdoor.max(by: { $0.elevationGain < $1.elevationGain }), a.elevationGain >= 50 { items.append(("Biggest climb", format.elevation(a.elevationGain), a)) }
        if let a = list.max(by: { $0.activeSeconds < $1.activeSeconds }) { items.append(("Longest session", Format.duration(a.activeSeconds), a)) }
        if let a = list.max(by: { ($0.trainingLoad ?? 0) < ($1.trainingLoad ?? 0) }), let load = a.trainingLoad, load > 0 {
            items.append(("Hardest effort", "Load \(Int(load))", a))
        }
        return Panel(title: "Big days", subtitle: "Click one to open it") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                ForEach(items, id: \.0) { title, value, activity in
                    NavigationLink(value: activity?.garminId ?? 0) {
                        RecordCell(title: title, value: value, activity: activity)
                    }
                    .buttonStyle(.plain)
                    .disabled(activity == nil)
                }
            }
        }
    }

    // MARK: Places and body

    private func places(_ y: Travels.Year) -> some View {
        var metrics = [
            Metric(label: "Countries", symbol: "globe.europe.africa", tint: .teal, value: y.countries.count.formatted(),
                   note: y.new.isEmpty ? nil : "\(y.new.count) for the first time"),
        ]
        if y.cities > 0 {
            metrics.append(Metric(label: "Cities", symbol: "building.2", tint: .blue, value: y.cities.formatted(),
                                  note: y.newCities > 0 ? "\(y.newCities) new" : nil))
        }
        return Panel(title: "Where you went", subtitle: "From where your outdoor activities started") {
            MetricRow(metrics: metrics)
            Text(y.countries.map { y.new.contains($0) ? "\($0.name) (new)" : $0.name }.joined(separator: " · "))
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bodyPanel(_ b: YearReview.Body) -> some View {
        var metrics: [Metric] = []
        if let sleep = b.sleep {
            metrics.append(Metric(label: "Sleep", symbol: "bed.double", tint: .indigo, value: Format.hoursMinutes(sleep), note: "A night on average"))
        }
        if let score = b.bestSleepScore, let date = b.bestSleepDate {
            metrics.append(Metric(label: "Best night", symbol: "moon.stars", tint: .purple, value: "Score \(score)",
                                  note: date.formatted(.dateTime.day().month(.abbreviated))))
        }
        if let hrv = b.hrv {
            metrics.append(Metric(label: "HRV", symbol: "waveform.path.ecg", tint: .teal, value: "\(hrv) ms", note: "Overnight average"))
        }
        if let start = b.restingStart, let end = b.restingEnd {
            let diff = end - start
            metrics.append(Metric(label: "Resting heart rate", symbol: "heart", tint: .red, value: "\(end) bpm",
                                  note: diff == 0 ? "Same as at the start of the year" : "\(abs(diff)) \(diff < 0 ? "lower" : "higher") than at the start of the year"))
        }
        if b.steps > 0 {
            metrics.append(Metric(label: "Steps", symbol: "shoeprints.fill", tint: .green, value: b.steps.formatted(),
                                  note: "\((b.steps / max(b.stepDays, 1)).formatted()) a day"))
        }
        return Panel(title: "Your body's year") { MetricRow(metrics: metrics) }
    }

    private func name(_ a: Activity) -> String { a.name.isEmpty ? Format.title(a.typeKey) : a.name }
}

/// One of the year's fastest efforts, with a trophy when it beat every year before.
private struct BestCell: View {
    let best: YearReview.Best
    @Environment(\.format) private var format
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: best.isRecord ? "trophy.fill" : "stopwatch")
                .foregroundStyle(best.isRecord ? .orange : .secondary).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(best.label).font(.subheadline).foregroundStyle(.secondary)
                Text(Format.duration(best.seconds)).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(hovering ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
    }

    private var caption: String {
        let date = best.activity.start.formatted(.dateTime.day().month(.abbreviated))
        guard let before = best.before else { return "Your first, \(date)" }
        let gap = Int((before - best.seconds).rounded())
        if gap > 0 { return "Best ever by \(Format.duration(Double(gap))), \(date)" }
        return "\(date). Best ever \(Format.duration(before))"
    }
}
