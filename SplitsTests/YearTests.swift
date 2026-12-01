import SwiftUI
import XCTest
@testable import Splits

@MainActor
final class YearTests: XCTestCase {
    private let calendar = Calendar.current

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func activity(_ id: Int64, _ key: String, _ start: Date, km: Double, minutes: Double, climb: Double = 0) -> Activity {
        let a = Activity(garminId: id)
        a.typeKey = key
        a.start = start
        a.distance = km * 1000
        a.movingDuration = minutes * 60
        a.duration = minutes * 60 + 60
        a.elevationGain = climb
        return a
    }

    private var sample: [Activity] {
        [
            activity(1, "running", date(2025, 3, 1), km: 10, minutes: 55),
            activity(2, "running", date(2025, 6, 1), km: 5, minutes: 27),
            activity(3, "running", date(2026, 1, 5, 6), km: 12, minutes: 62, climb: 80),
            activity(4, "running", date(2026, 1, 6), km: 8, minutes: 42),
            activity(5, "running", date(2026, 1, 7), km: 6, minutes: 31),
            activity(6, "cycling", date(2026, 4, 12, 10), km: 60, minutes: 150, climb: 400),
            activity(7, "paddelball", date(2026, 5, 2, 19), km: 0.4, minutes: 90),
            activity(8, "indoor_cycling", date(2026, 7, 1, 18), km: 30, minutes: 60, climb: 300),
        ]
    }

    func testTotalsAndComparison() {
        let r = YearReview(year: 2026, activities: sample, days: [], now: date(2026, 12, 31, 23))
        XCTAssertEqual(r.totals.activities, 6)
        XCTAssertEqual(r.totals.activeDays, 6)
        // Padel's few hundred metres don't count as distance; the indoor ride's climb isn't real.
        XCTAssertEqual(r.totals.distance, 116_000, accuracy: 0.1)
        XCTAssertEqual(r.totals.climb, 480, accuracy: 0.1)
        // Padel counts its whole session (91 min), the rest their moving time.
        XCTAssertEqual(r.totals.seconds, Double(62 + 42 + 31 + 150 + 91 + 60) * 60, accuracy: 0.1)
        XCTAssertEqual(r.previous.activities, 2)
        XCTAssertEqual(YearReview.change(Double(r.totals.activities), Double(r.previous.activities)), 200)
        XCTAssertFalse(r.isComplete)
        XCTAssertEqual(r.sports.first?.sport, .ride)
        XCTAssertEqual(r.sports.first { $0.sport == .run }?.count, 3)
        XCTAssertEqual(r.sports.first { $0.sport == .run }?.longest?.garminId, 3)
        XCTAssertEqual(r.streaks.longestDays, 3)
        XCTAssertEqual(r.busiestMonth, 4)  // the 150-minute ride beats January's three runs
        XCTAssertEqual(r.earliest?.garminId, 3)
        XCTAssertEqual(YearReview.years(sample), [2026, 2025])
    }

    func testThisYearComparesWithTheSameDaysLastYear() {
        // On 2 March 2026, only the year before's activities up to 2 March count: the run on 1 March, not June's.
        let r = YearReview(year: 2026, activities: sample, days: [], now: date(2026, 3, 2))
        XCTAssertEqual(r.totals.activities, 3)
        XCTAssertEqual(r.previous.activities, 1)
    }

    func testBestsAgainstEarlierYears() {
        let bests: [Int64: [String: Double]] = [
            1: ["1 km": 300, "5 km": 1600, "10 km": 3300],
            2: ["1 km": 290, "5 km": 1580],
            3: ["1 km": 295, "5 km": 1550, "10 km": 3400],
            4: ["1 km": 285],
        ]
        let r = YearReview(year: 2026, activities: sample, days: [], bests: bests, now: date(2026, 12, 31, 23))
        let byLabel = Dictionary(uniqueKeysWithValues: r.bests.map { ($0.label, $0) })
        XCTAssertEqual(byLabel["1 km"]?.seconds, 285)
        XCTAssertEqual(byLabel["1 km"]?.before, 290)
        XCTAssertTrue(byLabel["1 km"]?.isRecord ?? false)
        XCTAssertTrue(byLabel["5 km"]?.isRecord ?? false)
        XCTAssertFalse(byLabel["10 km"]?.isRecord ?? true)
        XCTAssertNil(byLabel["Half"])
    }

    func testBody() {
        var days: [Day] = []
        for i in 0..<90 {
            let d = Day(date: GarminDate.string(calendar.date(byAdding: .day, value: i, to: date(2026, 1, 1))!))
            d.restingHR = i < 30 ? 52 : (i >= 60 ? 48 : 50)
            d.sleepSeconds = 7 * 3600
            d.steps = 10_000
            d.sleepScore = i == 40 ? 95 : 70
            days.append(d)
        }
        let r = YearReview(year: 2026, activities: sample, days: days, now: date(2026, 12, 31, 23))
        XCTAssertEqual(r.body.restingStart, 52)
        XCTAssertEqual(r.body.restingEnd, 48)
        XCTAssertEqual(r.body.sleep, 7 * 3600)
        XCTAssertEqual(r.body.steps, 900_000)
        XCTAssertEqual(r.body.bestSleepScore, 95)
    }

    func testCardRenders() {
        let r = YearReview(year: 2026, activities: sample, days: [], now: date(2026, 12, 31, 23))
        XCTAssertNotNil(YearCard.png(review: r, countries: 3, format: Format(units: "metric")))
        let empty = YearReview(year: 2024, activities: sample, days: [], now: date(2026, 12, 31, 23))
        XCTAssertEqual(empty.totals.activities, 0)
        XCTAssertNotNil(YearCard.png(review: empty, countries: 0, format: Format(units: "statute_us")))
    }

    func testSlidesRender() {
        let r = YearReview(year: 2026, activities: sample, days: [], now: date(2026, 12, 31, 23))
        for imperial in [false, true] {
            let slides = YearSlides.make(r, place: nil, format: Format(units: imperial ? "statute_us" : "metric"))
            XCTAssertGreaterThan(slides.count, 6)
            XCTAssertEqual(Set(slides.map(\.id)).count, slides.count)
            for slide in slides {
                let view = VStack(alignment: .leading) { slide.content }
                    .environment(\.story, StoryStyle(u: 4, bg: slide.bg, dark: slide.dark))
                    .frame(width: 400, height: 700)
                XCTAssertNotNil(ImageRenderer(content: view).nsImage, slide.id)
            }
        }
        XCTAssertEqual(Format.title("boating_v2"), "Boating")
    }

    // MARK: Export

    func testCSVEscapingAndNumbers() {
        XCTAssertEqual(Export.Value.text("Morning run").csv, "Morning run")
        XCTAssertEqual(Export.Value.text("Run, easy").csv, "\"Run, easy\"")
        XCTAssertEqual(Export.Value.text("The \"long\" one").csv, "\"The \"\"long\"\" one\"")
        XCTAssertEqual(Export.Value.number(1234.5).csv, "1234.5")
        XCTAssertEqual(Export.Value.number(10_000).csv, "10000")
        XCTAssertEqual(Export.Value.number(3.14159).csv, "3.142")
        XCTAssertEqual(Export.Value.none.csv, "")
    }

    func testActivitiesTable() throws {
        let list = sample
        list[0].name = "Rain, wind"
        list[0].hrZones = [60, 300, 900, 400, 140]
        list[0].averageHR = 151
        let table = Export.activities(list)
        XCTAssertEqual(table.rows.count, 8)
        let lines = table.csv.components(separatedBy: "\r\n")
        XCTAssertTrue(lines[0].hasPrefix("id,start_local,name,type,sport,distance_m"))
        XCTAssertTrue(lines[1].hasPrefix("1,2025-03-01T08:00:00,\"Rain, wind\",running,run,10000,"))
        XCTAssertEqual(lines[1].components(separatedBy: ",").count, table.columns.count + 1)  // +1 for the comma in the name

        let json = try JSONSerialization.jsonObject(with: table.json()) as! [[String: Any]]
        XCTAssertEqual(json.count, 8)
        XCTAssertEqual(json[0]["name"] as? String, "Rain, wind")
        XCTAssertEqual(json[0]["avg_hr_bpm"] as? Double, 151)
        XCTAssertEqual(json[0]["hr_zone3_s"] as? Double, 900)
        XCTAssertTrue(json[1]["avg_hr_bpm"] is NSNull)
    }

    func testDaysAndBestsTables() throws {
        let d = Day(date: "2026-11-30")
        d.sleepSeconds = 25_000
        d.hrvStatus = "BALANCED"
        XCTAssertEqual(Export.days([d]).rows.first?.first, .text("2026-11-30"))
        let bests = Export.bests([3: ["5 km": 1550, "1 km": 295], 99: ["5 km": 1]], activities: sample)
        XCTAssertEqual(bests.rows.count, 2)  // 99 isn't a stored activity
        XCTAssertEqual(bests.rows[0][3], .text("1 km"))
        XCTAssertEqual(bests.rows[1][6], .number(310))  // 1550 s over 5 km
    }

    func testWriteMakesANewFolderEachTime() throws {
        let parent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }
        let tables = [Export.activities(sample), Export.days([])]
        let first = try Export.write(tables, format: .csv, into: parent)
        let second = try Export.write(tables, format: .json, into: parent)
        XCTAssertNotEqual(first, second)
        XCTAssertTrue(second.lastPathComponent.hasSuffix(" 2"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.appendingPathComponent("activities.csv").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.appendingPathComponent("days.json").path))
    }
}
