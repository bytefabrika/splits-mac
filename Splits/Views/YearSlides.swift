import SwiftUI

/// The story's slides for one year, skipping the ones it has no data for. Watch features keep plain names
/// ("Energy", "effect on fitness"), as everywhere else in the app.
enum YearSlides {
    static let night = Color(hex: "#101218")

    private static let earthKm = 40_075.0
    private static let marathonKm = 42.195
    private static let everestM = 8_849.0
    private static let eiffelM = 330.0
    private static let doughnutKcal = 250.0
    private static let poolM = 50.0
    private static let channelKm = 33.8
    private static let tourKm = 3_400.0
    private static let eiffelStairs = 1_665.0

    static func make(_ r: YearReview, place: Travels.Year?, format f: Format) -> [StorySlide] {
        var slides: [StorySlide] = []
        func add<V: View>(_ id: String, _ bg: String, dark: Bool = true, _ shape: StoryShape, _ emoji: String?, _ sticker: String? = nil,
                          @ViewBuilder _ content: () -> V) {
            slides.append(StorySlide(id: id, bg: Color(hex: bg), dark: dark, shape: shape, emoji: emoji, sticker: sticker,
                                     content: AnyView(content())))
        }
        let t = r.totals
        let km = t.distance / 1000

        add("intro", "#7cf29a", .orb, "🏁") {
            Kicker(r.isComplete ? "Your year in sports" : "Your year in sports, so far").rise(0)
            HugeText(text: String(r.year)).rise(1)
            Lead("Your watch saw everything. Let's talk about it.").rise(2)
        }

        add("activities", "#3cc8ff", .dots, "⌚", verdict(Double(t.activeDays), [(250, "Unstoppable"), (150, "Habit unlocked"), (60, "Solid"), (0, "It's a start")])) {
            Kicker("You pressed start").rise(0)
            BigNumber(value: Double(t.activities), unit: t.activities == 1 ? "time" : "times").rise(1)
            Lead("on **\(t.activeDays.formatted()) different days**." + (t.activeDays >= 183 ? " More days moving than not. Your sofa misses you." : " Every one of them counts.")).rise(2)
        }

        if t.distance > 0 {
            add("distance", "#ffc93c", .arc, "🌍", verdict(km, [(5000, "Globetrotter"), (2000, "Long hauler"), (500, "Going places"), (0, "Off you go")])) {
                Kicker("You covered").rise(0)
                BigNumber(value: f.distanceValue(t.distance), unit: f.distanceUnit).rise(1)
                Lead(km >= marathonKm
                     ? "That's **\(one(km / marathonKm)) marathons** back to back, or \(one(km / earthKm * 100))% of the way around the planet."
                     : "Every metre counts. Literally, your watch counted them.").rise(2)
            }
        }

        if t.seconds > 0 {
            add("time", "#ff8cc6", .ring, "⏱️") {
                Kicker("Time in motion").rise(0)
                BigNumber(value: t.seconds / 3600, unit: "hours").rise(1)
                Lead((t.seconds >= 86_400 ? "That's **\(one(t.seconds / 86_400)) full days**, or " : "That's ")
                     + "**\(Int(t.seconds / 2700).formatted()) TV episodes** you didn't watch.").rise(2)
            }
        }

        if t.calories >= doughnutKcal {
            add("calories", "#ffb03c", .dots, "🍩", "Treat earned") {
                Kicker("You burned off").rise(0)
                BigNumber(value: t.calories / doughnutKcal, unit: "doughnuts").rise(1)
                Lead("That's **\(Int(t.calories).formatted()) kcal**. We won't tell anyone how many you actually ate.").rise(2)
            }
        }

        if let top = r.sports.first {
            let most = max(r.sports.first?.seconds ?? 1, 1)
            let share = top.seconds / max(t.seconds, 1)
            add("sports", "#101218", dark: false, .stripes, emoji(top.sport),
                share > 0.7 ? "One true love" : r.sports.count >= 4 ? "All-rounder" : "Main character") {
                Kicker("Your number one").rise(0)
                StoryTitle(text: top.sport.label, color: top.sport.color).rise(1)
                StoryBars(rows: r.sports.prefix(5).map { ($0.sport.label, "\(Int(($0.seconds / 3600).rounded())) h", $0.seconds / most, $0.sport.color) }).rise(2)
            }
        }

        if let run = r.line(.run), run.distance > 0 {
            let full = r.marathons, half = r.halfMarathons
            let pace = run.seconds / (run.distance / 1000)
            add("run", "#ff4d6d", .orb, "👟", verdict(run.distance / 1000, [(2000, "Forrest mode"), (1000, "Road runner"), (300, "Getting serious"), (0, "Off and running")])) {
                Kicker("You ran").rise(0)
                BigNumber(value: f.distanceValue(run.distance), unit: f.distanceUnit).rise(1)
                Lead("Over **\(run.count.formatted()) \(run.count == 1 ? "run" : "runs")**."
                     + (full > 0 ? " Including **\(full == 1 ? "a marathon" : "\(full) marathons")**. Legend."
                        : half > 0 ? " Including **\(half == 1 ? "a half marathon" : "\(half) half marathons")**. Full one next?"
                        : " Every one of them started with getting out the door.")).rise(2)
                Facts(items: [
                    (f.pace(secondsPerKm: pace), "average pace"),
                    half + full > 0 ? ("\(half + full)", "runs of \(f.imperial ? "13.1 mi" : "21 km") or more")
                        : (f.distance(run.longest?.distance ?? 0, decimals: 1), "longest run"),
                ]).rise(3)
            }
        }

        if let ride = r.line(.ride) {
            let tours = ride.distance / 1000 / tourKm
            let hours = ride.seconds / 3600
            add("ride", "#7c5cff", dark: false, .ring, "🚲", verdict(ride.distance / 1000, [(3000, "Peloton material"), (1000, "Road warrior"), (200, "Spinning along"), (0, "Wheels turning")])) {
                Kicker("On two wheels, you rode").rise(0)
                if ride.distance > 0 {
                    BigNumber(value: f.distanceValue(ride.distance), unit: f.distanceUnit).rise(1)
                } else {
                    BigNumber(value: hours, format: one, unit: "hours").rise(1)
                }
                Lead(ride.distance <= 0 ? "All of it indoors, by the look of it. **\(ride.count) \(ride.count == 1 ? "ride" : "rides")** going nowhere, fast."
                     : tours >= 1 ? "That's **\(tours >= 2 ? "\(one(tours)) Tours de France" : "a whole Tour de France")**. Yellow jersey pending."
                     : "That's **\(Int((tours * 100).rounded()))% of a Tour de France**. The pros are a little worried.").rise(2)
                Facts(items: [
                    ride.longest.map { $0.distance > 0 ? (f.distance($0.distance, decimals: 1), "longest ride") : (Format.duration($0.activeSeconds), "longest ride") } ?? ("–", "longest ride"),
                    ride.distance > 0 && ride.seconds > 0 ? (f.speed(metresPerSecond: ride.distance / ride.seconds), "average speed") : ("\(ride.count)", ride.count == 1 ? "ride" : "rides"),
                ]).rise(3)
            }
        }

        if let swim = r.line(.swim) {
            let swimKm = swim.distance / 1000
            add("swim", "#5ce1e6", .arc, "🌊", verdict(swimKm, [(100, "Half fish"), (30, "Water baby"), (0, "Making waves")])) {
                Kicker("In the water, you swam").rise(0)
                if swim.distance > 0 {
                    BigNumber(value: swimKm >= 10 ? f.distanceValue(swim.distance) : swim.distance * (f.imperial ? 1.0936 : 1),
                              format: swimKm >= 10 ? one : { Int($0.rounded()).formatted() },
                              unit: swimKm >= 10 ? f.distanceUnit : f.imperial ? "yd" : "m").rise(1)
                } else {
                    BigNumber(value: swim.seconds / 3600, format: one, unit: "hours").rise(1)
                }
                Lead(swimKm >= channelKm ? "Far enough to **cross the English Channel\(swimKm >= channelKm * 2 ? " \(one(swimKm / channelKm)) times" : "")**. Mind the ferries."
                     : swim.distance > 0 ? "That's **\(Int(swim.distance / poolM).formatted()) lengths** of an Olympic pool. Flip turns not counted."
                     : "Every length counts, even the ones you lost count of.").rise(2)
                Facts(items: [
                    ("\(swim.count)", swim.count == 1 ? "swim" : "swims"),
                    swim.longest.map { $0.distance > 0 ? ("\(Int($0.distance).formatted()) m", "longest swim") : (Format.duration($0.activeSeconds), "longest swim") } ?? ("–", ""),
                ]).rise(3)
            }
        }

        if let racket = r.line(.racket) {
            let matches = racket.count
            let calories = r.activities.filter { $0.sport == .racket }.reduce(0) { $0 + ($1.calories ?? 0) }
            let topHR = r.activities.filter { $0.sport == .racket }.compactMap(\.maxHR).max()
            add("racket", "#2f5bff", dark: false, .stripes, "🎾", verdict(Double(matches), [(100, "Lives on court"), (40, "Court addict"), (10, "Hooked"), (0, "Rookie")])) {
                Kicker("On the court").rise(0)
                BigNumber(value: Double(matches), unit: matches == 1 ? "match" : "matches").rise(1)
                Lead("**\(one(racket.seconds / 3600)) hours** of smashes, lobs and volleys."
                     + (calories > 0 ? " That burned **\(Int(calories).formatted()) kcal**, so the drinks after are on you." : " The net never stood a chance.")).rise(2)
                Facts(items: [
                    (Format.duration(racket.longest?.activeSeconds ?? 0), "longest match"),
                    topHR.map { ("\(Int($0)) bpm", "top heart rate") } ?? (Format.duration(racket.seconds / Double(max(matches, 1))), "average match"),
                ]).rise(3)
            }
        }

        let others = r.otherTypes
        if !others.isEmpty && r.typeCount >= 2 {
            add("others", "#f7f1e3", .dots, "🎲", r.typeCount >= 8 ? "Try-it-all" : "Curious mind") {
                Kicker("You logged").rise(0)
                BigNumber(value: Double(r.typeCount), unit: r.typeCount == 1 ? "kind of activity" : "kinds of activity").rise(1)
                Lead("And some of them weren't the usual suspects:").rise(2)
                Chips(items: others.prefix(6).map { ($0.name, "×\($0.count)") }).rise(3)
            }
        }

        let monthHours = (1...12).map { m in r.months.filter { $0.month == m }.reduce(0) { $0 + $1.hours } }
        if let busiest = r.busiestMonth, monthHours[busiest - 1] > 0 {
            let names = Calendar.current.monthSymbols
            let lastMonth = (monthHours.lastIndex { $0 > 0 } ?? 0)
            let soFar = Array(monthHours[0...lastMonth])
            let quietest = soFar.firstIndex(of: soFar.min() ?? 0) ?? 0
            add("months", "#c18cff", .orb, "🔥") {
                Kicker("You were on fire in").rise(0)
                StoryTitle(text: names[busiest - 1]).rise(1)
                StoryMonths(hours: monthHours, peak: busiest - 1).rise(2)
                Lead("**\(Int(monthHours[busiest - 1].rounded())) hours** that month."
                     + (quietest != busiest - 1 ? " \(names[quietest])? We don't talk about \(names[quietest])." : "")).rise(3)
            }
        }

        if let time = r.timeOfDay?.time {
            let persona: (String, String, String) = switch time {
            case .early, .morning: ("Early bird", "🌅", "Most of your sessions started before noon. Coffee optional, apparently.")
            case .afternoon: ("Lunch break hero", "🥪", "Afternoons were your thing. Who needs a sandwich at the desk?")
            case .evening: ("After-work warrior", "🌆", "Laptop shut, shoes on. Evenings were yours.")
            case .night: ("Night owl", "🦉", "You trained while everyone else was asleep. Respect.")
            }
            add("habits", "#ff6b4a", .dots, persona.1, "Your type") {
                Kicker(persona.0.first.map { "AEIOU".contains($0) } == true ? "You are an" : "You are a").rise(0)
                StoryTitle(text: persona.0).rise(1)
                Lead(persona.2).rise(2)
                Facts(items: [
                    r.favouriteWeekday.map { ("\(Calendar.current.weekdaySymbols[$0.day - 1])s", "your favourite day") } ?? ("–", ""),
                    ("\(r.streaks.longestDays) \(r.streaks.longestDays == 1 ? "day" : "days")", "longest streak"),
                ]).rise(3)
            }
        }

        if r.heartbeats > 0 {
            let beats = r.heartbeats
            let million = beats >= 1_000_000
            let h = r.hardest
            add("heart", "#e8174a", dark: false, .ring, "❤️", (h?.aerobicEffect ?? 0) >= 4.5 ? "Full send" : "Heart of gold") {
                Kicker("While you trained, your heart beat").rise(0)
                BigNumber(value: million ? beats / 1_000_000 : beats, format: million ? one : { Int($0.rounded()).formatted() },
                          unit: million ? "million times" : "times").rise(1)
                Lead(h.map { "The toughest one: **\(md(name($0)))** on \(day($0.start)), with an effect on fitness of **\(one($0.aerobicEffect ?? 0))** out of 5." + (($0.aerobicEffect ?? 0) >= 5 ? " That's the top of the scale. Brave." : "") }
                     ?? "Thump, thump. Every single one of them counted.").rise(2)
            }
        }

        if let temps = r.temperatures {
            let low = temperature(temps.min, f), high = temperature(temps.max, f)
            add("weather", "#bfe3ff", .arc, temps.max - temps.min >= 25 ? "🌦️" : temps.min <= 0 ? "🥶" : "☀️",
                temps.min <= 0 && temps.max >= 30 ? "All-weather" : temps.min <= 0 ? "Frost-proof" : temps.max >= 30 ? "Heat-proof" : "Fair-weather friend") {
                Kicker("Rain or shine, from").rise(0)
                StoryTitle(text: "\(low) to \(high)").rise(1)
                Lead("The coldest and hottest your watch logged. It sits on your wrist, so let's call it the “felt like” temperature.").rise(2)
                Facts(items: [("🥶 \(low)", "coldest"), ("🥵 \(high)", "hottest")]).rise(3)
            }
        }

        if t.climb >= 100 {
            add("climb", "#d4f23c", .arc, "⛰️", t.climb >= everestM ? "Summit club" : "Uphill fan") {
                Kicker("You climbed").rise(0)
                BigNumber(value: f.imperial ? t.climb / 0.3048 : t.climb, unit: f.imperial ? "ft" : "m").rise(1)
                Lead(t.climb >= everestM ? "That's **Mount Everest \(one(t.climb / everestM)) times**. No sherpa needed."
                     : "That's the **Eiffel Tower \(Int((t.climb / eiffelM).rounded())) times**. Stairs included.").rise(2)
            }
        }

        if let place, !place.countries.isEmpty {
            let n = place.countries.count
            add("places", "#9be7c4", .arc, "🗺️", n >= 5 ? "Globetrotter" : n >= 2 ? "Border hopper" : "Home turf") {
                Kicker("You moved in").rise(0)
                BigNumber(value: Double(n), unit: n == 1 ? "country" : "countries").rise(1)
                Lead((place.cities > 1 ? "Across **\(place.cities) cities**" : "Right where you are")
                     + (place.new.isEmpty ? "." : ", \(place.new.count == 1 ? "one of them" : "\(place.new.count) of them") for the first time.")).rise(2)
                Chips(items: place.countries.prefix(n > 6 ? 5 : 6).map { ($0.name, place.new.contains($0) ? "new" : nil) }
                      + (n > 6 ? [("+\(n - 5) more", String?.none)] : [])).rise(3)
            }
        }

        if let longest = r.sports.first?.longest {
            let sport = longest.sport
            add("longest", "#101218", dark: false, .ring, "🏆", "Big day") {
                Kicker("Remember \(day(longest.start))?").rise(0)
                if longest.hasDistance {
                    BigNumber(value: f.distanceValue(longest.distance), format: one, unit: f.distanceUnit, color: sport.color).rise(1)
                } else {
                    BigNumber(value: longest.activeSeconds / 3600, format: one, unit: "hours", color: sport.color).rise(1)
                }
                Lead("Your longest \(noun(sport)) of the year"
                     + (longest.hasDistance ? ", done in **\(Format.duration(longest.activeSeconds))**." : ".")
                     + (r.maxHR.map { " Your heart hit **\($0) bpm** at some point this year. Hope it was worth it." } ?? "")).rise(2)
            }
        }

        let records = r.records
        if !records.isEmpty {
            add("records", "#ffef5a", .stripes, "⚡", records.count >= 3 ? "Record breaker" : "Faster than ever") {
                Kicker("This year you set").rise(0)
                BigNumber(value: Double(records.count), unit: records.count == 1 ? "personal best" : "personal bests").rise(1)
                Lead("Your fastest ever, found inside your runs. Was someone chasing you?").rise(2)
                Chips(items: records.map { ($0.label, Format.duration($0.seconds)) }).rise(3)
            }
        } else if let fast = r.fastestRun, let pace = fast.paceSecondsPerKm {
            add("fastest", "#ffef5a", .stripes, "⚡", "Speed demon") {
                Kicker("Your fastest run, on \(day(fast.start))").rise(0)
                StoryTitle(text: f.pace(secondsPerKm: pace)).rise(1)
                Lead("Over **\(f.distance(fast.distance, decimals: 1))**, done in \(Format.duration(fast.movingDuration)). Was someone chasing you?").rise(2)
            }
        }

        let b = r.body
        if let sleep = b.sleep, b.sleepNights >= 30 {
            let hours = Double(sleep) / 3600
            add("sleep", "#2b2d6e", dark: false, .dots, "😴", hours >= 8 ? "Sleep champion" : hours >= 7 ? "Well rested" : "Running on coffee") {
                Kicker("You slept").rise(0)
                BigNumber(value: hours, format: one, unit: "hours a night").rise(1)
                Lead("That's **\(Int((Double(b.sleepTotal) / 86_400).rounded())) whole days** asleep this year."
                     + (b.bestSleepDate.map { " Your best night was \(day($0)), with a score of **\(b.bestSleepScore ?? 0)**." } ?? "")).rise(2)
                if let hrv = b.hrv {
                    Facts(items: [(Format.hoursMinutes(sleep), "a night on average"), ("\(hrv) ms", "overnight HRV")]).rise(3)
                }
            }
        }

        if let start = b.restingStart, let end = b.restingEnd, end < start {
            add("resting", "#ffb4a2", .orb, "💓", "Fitter heart") {
                Kicker("At rest, your heart slowed to").rise(0)
                BigNumber(value: Double(end), unit: "bpm").rise(1)
                Lead("That's **\(start - end) \(start - end == 1 ? "beat" : "beats") a minute fewer** than at the start of the year. A fitter heart does the same work with less.").rise(2)
            }
        }

        if b.steps >= 10_000 {
            let million = b.steps >= 1_000_000
            add("steps", "#ffd6a5", .dots, "🦶", verdict(Double(b.steps), [(4e6, "Step machine"), (2e6, "Sole survivor"), (0, "One foot forward")])) {
                Kicker("All year, you took").rise(0)
                BigNumber(value: million ? Double(b.steps) / 1_000_000 : Double(b.steps), format: million ? one : { Int($0.rounded()).formatted() },
                          unit: million ? "million steps" : "steps").rise(1)
                Lead("That's the **Eiffel Tower's \(Int(eiffelStairs).formatted()) stairs \(Int(Double(b.steps) / eiffelStairs).formatted()) times**. And yes, there was a lift.").rise(2)
            }
        }

        if r.favourites > 0 {
            add("favourites", "#ff8cc6", .orb, "💛") {
                Kicker("You hearted").rise(0)
                BigNumber(value: Double(r.favourites), unit: r.favourites == 1 ? "activity" : "activities").rise(1)
                Lead("So you do have favourites. We won't tell the others.").rise(2)
            }
        }

        let p = r.previous
        if p.activities > 0 {
            let byDistance = p.distance > 0 && t.distance > 0
            let change = byDistance ? (t.distance / p.distance - 1) * 100 : (Double(t.activities) / Double(p.activities) - 1) * 100
            let up = change >= 0
            add("previous", up ? "#7cf29a" : "#bfe3ff", .arc, up ? "📈" : "📉", up ? (change >= 50 ? "Glow-up" : "Levelled up") : "Rest year") {
                Kicker(r.isComplete ? "Compared with \(r.year - 1)" : "Compared with this time in \(r.year - 1)").rise(0)
                BigNumber(value: abs(change), format: { "\(up ? "+" : "−")\(Int($0.rounded()))" }, unit: "%").rise(1)
                Lead(up ? "\(byDistance ? "More distance" : "More activities") than the year before. Look at you go."
                     : "\(byDistance ? "Less distance" : "Fewer activities") than the year before. Quality over quantity, right?").rise(2)
                Facts(items: [
                    ("\(p.activities.formatted()) → \(t.activities.formatted())", "activities"),
                    ("\(Int(p.seconds / 3600)) → \(Int(t.seconds / 3600)) h", "time"),
                ]).rise(3)
            }
        }

        return slides
    }

    // MARK: Helpers

    private static func verdict(_ value: Double, _ levels: [(Double, String)]) -> String {
        levels.first { value >= $0.0 }?.1 ?? levels.last!.1
    }

    /// One decimal under 100, none above: "3.4", "212".
    static func one(_ v: Double) -> String {
        v >= 100 ? Int(v.rounded()).formatted() : v.formatted(.number.precision(.fractionLength(1)))
    }

    private static func day(_ date: Date) -> String { date.formatted(.dateTime.day().month(.wide)) }

    private static func temperature(_ c: Double, _ f: Format) -> String {
        f.imperial ? "\(Int((c * 9 / 5 + 32).rounded()))°F" : "\(Int(c.rounded()))°C"
    }

    private static func name(_ a: Activity) -> String { a.name.isEmpty ? Format.title(a.typeKey) : a.name }

    /// Activity names can hold * or _, which would turn into bold or italics.
    private static func md(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "*", with: "\\*")
            .replacingOccurrences(of: "_", with: "\\_").replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "`", with: "\\`")
    }

    private static func emoji(_ s: Sport) -> String {
        switch s {
        case .run: "🏃"; case .ride: "🚴"; case .swim: "🏊"; case .walk: "🚶"; case .hike: "🥾"; case .strength: "🏋️"
        case .mindful: "🧘"; case .racket: "🎾"; case .team: "⚽"; case .water: "🚣"; case .snow: "⛷️"; case .other: "⭐"
        }
    }

    private static func noun(_ s: Sport) -> String {
        switch s {
        case .run: "run"; case .ride: "ride"; case .swim: "swim"; case .walk: "walk"; case .hike: "hike"
        case .racket: "match"; case .team: "game"; case .water: "paddle"; case .snow: "day on the snow"
        default: "session"
        }
    }
}
