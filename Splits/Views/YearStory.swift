import Combine
import SwiftUI

// The Year in Sports story: full-colour slides one after another, like a phone story. Progress bars on top,
// each slide moves on by itself, click the right side (or →, space) to skip, the left side (or ←) to go back,
// press and hold to pause. The last slide is the ending, which stays.

/// Decorative shapes behind a slide.
enum StoryShape { case orb, ring, stripes, dots, arc, confetti }

struct StorySlide: Identifiable {
    let id: String
    let bg: Color
    /// Dark text on bright backgrounds, light text on dark ones.
    var dark = true
    var shape: StoryShape = .orb
    /// A big emoji that bobs in the corner.
    var emoji: String?
    /// A tilted sticker with a short verdict.
    var sticker: String?
    let content: AnyView
}

/// Sizes and colours for the slide being shown, so the parts scale with the frame.
struct StoryStyle {
    /// 1% of the frame's width.
    var u: CGFloat = 4
    var bg: Color = .black
    var dark = true
    var ink: Color { dark ? Color(red: 0.063, green: 0.071, blue: 0.094) : Color(red: 0.957, green: 0.961, blue: 0.969) }
    var soft: Color { ink.opacity(0.72) }
    var faint: Color { ink.opacity(dark ? 0.12 : 0.1) }

    func clamp(_ v: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { min(max(v, low), high) }
    /// The display face: heavy, rounded and a little narrow.
    func display(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded).width(.condensed) }
}

private struct StoryStyleKey: EnvironmentKey { static let defaultValue = StoryStyle() }

extension EnvironmentValues {
    var story: StoryStyle {
        get { self[StoryStyleKey.self] }
        set { self[StoryStyleKey.self] = newValue }
    }
}

extension Color {
    /// "#7cf29a"
    init(hex: String) {
        let v = UInt64(hex.dropFirst(), radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
}

struct StoryPlayer<Ending: View>: View {
    let slides: [StorySlide]
    @ViewBuilder var ending: Ending

    static var seconds: Double { 6.5 }
    #if DEBUG
    /// `-storySlide 14` opens the story on that slide, for screenshots.
    @State private var index = UserDefaults.standard.integer(forKey: "storySlide")
    #else
    @State private var index = 0
    #endif
    @State private var elapsed = 0.0
    @State private var paused = false
    @State private var pressedAt: Date?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var active

    private var count: Int { slides.count + 1 }
    private var isEnd: Bool { index >= slides.count }
    private let tick = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { g in
            let height = min(g.size.height - 40, 880)
            let width = height * 9 / 16
            HStack(spacing: 22) {
                arrow("chevron.left", disabled: index == 0) { go(-1) }
                frame(width: width, height: height)
                arrow("chevron.right", disabled: isEnd) { go(1) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.rightArrow) { go(1); return .handled }
        .onKeyPress(.space) { go(1); return .handled }
        .onKeyPress(.leftArrow) { go(-1); return .handled }
        .onReceive(tick) { _ in
            // Waits while held, while on the ending, and while the window isn't the one in front.
            guard !paused, !isEnd, active == .key else { return }
            elapsed += 0.05
            if elapsed >= Self.seconds { go(1) }
        }
    }

    private func frame(width: CGFloat, height: CGFloat) -> some View {
        let slide = isEnd ? nil : slides[index]
        let style = StoryStyle(u: width / 100, bg: slide?.bg ?? Color(hex: "#101218"), dark: slide?.dark ?? false)
        return ZStack(alignment: .topLeading) {
            style.bg
            ShapesView(shape: slide?.shape ?? .confetti).id("shapes-\(index)")

            Group {
                if let slide {
                    VStack(alignment: .leading, spacing: 0) { slide.content }
                        .padding(.horizontal, 7 * style.u)
                        .padding(.top, 90)
                        .padding(.bottom, 56)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                } else {
                    ending
                        .padding(.horizontal, 6 * style.u)
                        .padding(.top, 9 * style.u)
                        .padding(.bottom, 5 * style.u)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .id("slide-\(index)")
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: reduceMotion ? 0 : 18)), removal: .opacity))

            if let emoji = slide?.emoji {
                EmojiView(emoji: emoji).id("emoji-\(index)")
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 9 * style.u + 30).padding(.trailing, 7 * style.u)
            }
            if let sticker = slide?.sticker {
                StickerView(text: sticker).id("sticker-\(index)")
                    .padding(.top, 11 * style.u + 34).padding(.leading, 7 * style.u)
            }

            progress(style)

            if !isEnd { tapZones(width: width) }
        }
        .environment(\.story, style)
        .foregroundStyle(style.ink)
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 30, y: 18)
        .animation(.easeOut(duration: 0.35), value: index)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Year in Sports, \(min(index + 1, count)) of \(count)")
        .accessibilityAction(named: "Next") { go(1) }
        .accessibilityAction(named: "Previous") { go(-1) }
    }

    private func progress(_ style: StoryStyle) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(i < index ? style.ink : style.faint)
                        if i == index && !isEnd {
                            Capsule().fill(style.ink).frame(width: g.size.width * min(elapsed / Self.seconds, 1))
                        }
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .accessibilityHidden(true)
    }

    /// Click the left third to go back, the rest to go on; press and hold to pause.
    private func tapZones(width: CGFloat) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if pressedAt == nil { pressedAt = Date(); paused = true }
                }
                .onEnded { value in
                    let held = pressedAt.map { Date().timeIntervalSince($0) >= 0.25 } ?? false
                    pressedAt = nil
                    paused = false
                    if !held { go(value.location.x < width / 3 ? -1 : 1) }
                })
    }

    private func arrow(_ symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title2.weight(.semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .background(.regularMaterial, in: Circle())
        .opacity(disabled ? 0.3 : 1)
        .disabled(disabled)
        .help(symbol == "chevron.left" ? "Previous (←)" : "Next (→)")
    }

    private func go(_ step: Int) {
        let next = min(max(index + step, 0), count - 1)
        elapsed = 0
        if next != index { index = next }
    }
}

// MARK: Parts

private struct Rise: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 24)
            .onAppear { withAnimation(.spring(duration: 0.55, bounce: 0.3).delay(Double(min(order, 4)) * 0.08)) { shown = true } }
    }
}

extension View {
    /// Rises into place when the slide appears, a little after the part above it.
    func rise(_ order: Int) -> some View { modifier(Rise(order: order)) }
}

/// The small line above the number.
struct Kicker: View {
    let text: String
    @Environment(\.story) private var s
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: s.clamp(5 * s.u, 17, 24), weight: .bold)).foregroundStyle(s.soft)
            .padding(.bottom, 6).fixedSize(horizontal: false, vertical: true)
    }
}

/// A sentence under the number; **bold** marks the punchline.
struct Lead: View {
    let text: String
    @Environment(\.story) private var s
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(LocalizedStringKey(text)).font(.system(size: s.clamp(5.4 * s.u, 17, 25), weight: .regular))
            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }
}

/// A word set big, like a sport or a month.
struct StoryTitle: View {
    let text: String
    var color: Color?
    @Environment(\.story) private var s
    var body: some View {
        Text(text).font(s.display(15 * s.u)).foregroundStyle(color ?? s.ink)
            .lineLimit(2).minimumScaleFactor(0.5).padding(.bottom, 18)
    }
}

/// The year, as big as it gets.
struct HugeText: View {
    let text: String
    @Environment(\.story) private var s
    var body: some View {
        Text(text).font(s.display(40 * s.u)).lineLimit(1).minimumScaleFactor(0.5).padding(.bottom, 16)
    }
}

/// A number that counts up from zero when the slide appears, with its unit.
struct BigNumber: View {
    let value: Double
    var format: (Double) -> String = { Int($0.rounded()).formatted() }
    var unit: String?
    var color: Color?
    @Environment(\.story) private var s
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0.15 * 26 * 0.3 * s.u) {
            CountingText(value: shown, format: format).font(s.display(26 * s.u))
            if let unit { Text(unit).font(s.display(7.8 * s.u)) }
        }
        .foregroundStyle(color ?? s.ink)
        .lineLimit(1).minimumScaleFactor(0.4)
        .padding(.bottom, 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(format(value)) \(unit ?? "")")
        .onAppear {
            if reduceMotion { shown = value } else { withAnimation(.easeOut(duration: 1.1)) { shown = value } }
        }
    }
}

/// Text that redraws its number on every frame of an animation.
private struct CountingText: View, Animatable {
    var value: Double
    let format: (Double) -> String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text(format(value)).monospacedDigit() }
}

/// Two facts in ink boxes, tilted towards each other.
struct Facts: View {
    let items: [(value: String, label: String)]
    @Environment(\.story) private var s
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(items.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 4) {
                    Text(items[i].value).font(s.display(s.clamp(7 * s.u, 20, 32))).lineLimit(1).minimumScaleFactor(0.5)
                    Text(items[i].label).font(.system(size: 13, weight: .semibold)).opacity(0.75).lineLimit(2)
                }
                .foregroundStyle(s.bg)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(s.ink, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .rotationEffect(.degrees(i == 0 ? -2 : 2))
            }
        }
        .padding(.top, 24)
    }
}

/// Bars that grow in, one per row: a label, a value and how much of the biggest.
struct StoryBars: View {
    let rows: [(label: String, value: String, share: Double, color: Color)]
    @Environment(\.story) private var s
    @State private var grown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(rows.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(rows[i].label).font(.system(size: s.clamp(4.4 * s.u, 15, 19), weight: .bold))
                        Spacer()
                        Text(rows[i].value).font(.system(size: s.clamp(4.4 * s.u, 15, 19), weight: .semibold)).monospacedDigit()
                            .foregroundStyle(s.soft)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(s.faint)
                            Capsule().fill(rows[i].color)
                                .frame(width: grown ? max(g.size.width * rows[i].share, 8) : 0)
                                .animation(.spring(duration: 0.9, bounce: 0.3).delay(0.2 + Double(i) * 0.08), value: grown)
                        }
                    }
                    .frame(height: max(3.6 * s.u, 12))
                }
            }
        }
        .onAppear { grown = true }
    }
}

/// Twelve bars, the busiest month in ink.
struct StoryMonths: View {
    let hours: [Double]
    let peak: Int
    @Environment(\.story) private var s
    @State private var grown = false

    var body: some View {
        let top = max(hours.max() ?? 1, 0.01)
        HStack(alignment: .bottom, spacing: 1.4 * s.u) {
            ForEach(0..<12, id: \.self) { i in
                VStack(spacing: 6) {
                    GeometryReader { g in
                        VStack {
                            Spacer(minLength: 0)
                            UnevenRoundedRectangle(topLeadingRadius: 99, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: 99)
                                .fill(i == peak ? s.ink : s.faint)
                                .frame(height: grown ? max(g.size.height * hours[i] / top, g.size.height * 0.03) : 0)
                                .animation(.spring(duration: 0.8, bounce: 0.3).delay(0.1 + Double(i) * 0.04), value: grown)
                        }
                    }
                    Text(Calendar.current.veryShortMonthSymbols[i]).font(.system(size: s.clamp(3.2 * s.u, 11, 14), weight: .bold))
                        .foregroundStyle(s.soft)
                }
            }
        }
        .frame(height: 34 * s.u * 16 / 9 * 0.55)
        .padding(.bottom, 20)
        .onAppear { grown = true }
        .accessibilityHidden(true)
    }
}

/// Tilted pills, like stickers on a laptop.
struct Chips: View {
    let items: [(String, String?)]
    @Environment(\.story) private var s
    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 6) {
                    Text(items[i].0)
                    if let extra = items[i].1 { Text(extra).opacity(0.6) }
                }
                .font(.system(size: s.clamp(4.2 * s.u, 14, 18), weight: .bold))
                .foregroundStyle(s.bg)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(s.ink, in: Capsule())
                .rotationEffect(.degrees(i % 2 == 0 ? -2 : 2))
            }
        }
        .padding(.top, 18)
    }
}

/// Lays its children out in rows, wrapping when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                      height: rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        var current: [Int] = [], x: CGFloat = 0, h: CGFloat = 0
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            if !current.isEmpty && x + spacing + size.width > width {
                rows.append((current, x, h)); current = []; x = 0; h = 0
            }
            x += (current.isEmpty ? 0 : spacing) + size.width
            h = max(h, size.height)
            current.append(i)
        }
        if !current.isEmpty { rows.append((current, x, h)) }
        return rows
    }
}

// MARK: Decoration

private struct EmojiView: View {
    let emoji: String
    @Environment(\.story) private var s
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var up = false

    var body: some View {
        Text(emoji).font(.system(size: 17 * s.u))
            .scaleEffect(shown ? 1 : 0.2)
            .opacity(shown ? 1 : 0)
            .offset(y: up ? -1.2 * s.u : 1.2 * s.u)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.spring(duration: 0.6, bounce: 0.5).delay(0.2)) { shown = true }
                if !reduceMotion { withAnimation(.easeInOut(duration: 1.5).repeatForever().delay(0.8)) { up = true } }
            }
    }
}

private struct StickerView: View {
    let text: String
    @Environment(\.story) private var s
    @State private var shown = false

    var body: some View {
        Text(text.uppercased())
            .font(s.display(s.clamp(4.6 * s.u, 15, 21)))
            .tracking(0.5)
            .foregroundStyle(s.bg)
            .padding(.horizontal, 0.8 * 4.6 * s.u).padding(.vertical, 0.35 * 4.6 * s.u)
            .background(s.ink, in: RoundedRectangle(cornerRadius: 0.6 * 4.6 * s.u, style: .continuous))
            .rotationEffect(.degrees(-6))
            .scaleEffect(shown ? 1 : 0.3)
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.spring(duration: 0.55, bounce: 0.55).delay(0.45)) { shown = true } }
    }
}

/// Soft circles, rings, stripes and dots behind the words; confetti on the ending.
private struct ShapesView: View {
    let shape: StoryShape
    @Environment(\.story) private var s
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false
    @State private var drift = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width / 100, h = g.size.height / 100
            ZStack(alignment: .topLeading) {
                switch shape {
                case .orb:
                    blob(Circle().fill(s.faint), size: 95 * w, x: g.size.width - 55 * w, y: -25 * w, delay: 0)
                    blob(Circle().fill(s.faint), size: 30 * w, x: -8 * w, y: 92 * h - 30 * w, delay: 0.1)
                    blob(Circle().fill(s.ink).opacity(0.85), size: 12 * w, x: g.size.width - 30 * w, y: 94 * h - 12 * w, delay: 0.2)
                case .ring:
                    blob(Circle().strokeBorder(s.faint, lineWidth: 9 * w), size: 120 * w, x: -30 * w, y: g.size.height - 60 * w, delay: 0)
                    blob(Circle().strokeBorder(s.faint, lineWidth: 5 * w), size: 60 * w, x: g.size.width - 40 * w, y: -10 * w, delay: 0.1)
                    blob(Circle().fill(s.ink).opacity(0.8), size: 8 * w, x: 12 * w, y: 93 * h - 8 * w, delay: 0.2)
                case .dots:
                    Canvas { context, size in
                        let step = 7 * w
                        var y: CGFloat = 0
                        while y < size.height * 0.55 {
                            var x: CGFloat = 0
                            while x < size.width {
                                let fade = max(0, 1 - (y / (size.height * 0.55)) - x / size.width * 0.3)
                                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: step * 0.44, height: step * 0.44)),
                                             with: .color(s.faint.opacity(fade)))
                                x += step
                            }
                            y += step
                        }
                    }
                    .opacity(grown ? 1 : 0)
                    blob(Circle().fill(s.faint), size: 70 * w, x: g.size.width - 45 * w, y: g.size.height - 50 * w, delay: 0.1)
                    blob(Circle().strokeBorder(s.ink, lineWidth: 3 * w).opacity(0.7), size: 14 * w, x: 10 * w, y: 95 * h - 14 * w, delay: 0.2)
                case .stripes:
                    HStack(spacing: 5 * w) {
                        ForEach(0..<20, id: \.self) { _ in Rectangle().fill(s.faint).frame(width: 4 * w) }
                    }
                    .frame(width: 160 * w, height: 40 * h, alignment: .leading)
                    .clipped()
                    .rotationEffect(.degrees(-18))
                    .offset(x: -30 * w, y: -8 * h)
                    .scaleEffect(grown ? 1 : 0, anchor: .topLeading)
                    blob(Circle().fill(Color(hex: "#3cc8ff").opacity(0.25)), size: 50 * w, x: g.size.width - 32 * w, y: g.size.height - 36 * w, delay: 0.1)
                    blob(Circle().fill(Color(hex: "#ffc93c").opacity(0.3)), size: 22 * w, x: -6 * w, y: 78 * h - 22 * w, delay: 0.2)
                case .arc:
                    blob(Circle().fill(s.faint), size: 140 * w, x: -20 * w, y: g.size.height - 35 * w, delay: 0)
                    blob(Circle().fill(s.faint), size: 140 * w, x: -20 * w, y: g.size.height - 25 * w, delay: 0.1)
                    blob(Circle().strokeBorder(s.ink, lineWidth: 2.5 * w).opacity(0.75), size: 16 * w, x: g.size.width - 26 * w, y: g.size.height - 52 * w, delay: 0.2)
                case .confetti:
                    if !reduceMotion { Confetti(width: g.size.width, height: g.size.height) }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.spring(duration: 0.9, bounce: 0.35)) { grown = true }
            if !reduceMotion { withAnimation(.easeInOut(duration: 7).repeatForever()) { drift = true } }
        }
    }

    private func blob(_ view: some View, size: CGFloat, x: CGFloat, y: CGFloat, delay: Double) -> some View {
        view.frame(width: size, height: size)
            .scaleEffect(grown ? 1 : 0)
            .animation(.spring(duration: 0.9, bounce: 0.35).delay(delay), value: grown)
            .rotationEffect(.degrees(drift ? 12 : 0))
            .offset(x: x + (drift ? size * 0.03 : 0), y: y - (drift ? size * 0.02 : 0))
    }
}

private struct Confetti: View {
    let width: CGFloat
    let height: CGFloat
    @State private var fallen = false
    private static let colors = ["#7cf29a", "#3cc8ff", "#ffc93c", "#ff8cc6", "#c18cff"].map(Color.init(hex:))

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<28, id: \.self) { i in
                let u = width / 100
                let round = i % 5 == 3
                RoundedRectangle(cornerRadius: round ? 99 : 1)
                    .fill(Self.colors[i % 5])
                    .frame(width: round ? 3 * u : 2.4 * u, height: round ? 3 * u : 4.4 * u)
                    .rotationEffect(.degrees(fallen ? 720 : 0))
                    .offset(x: CGFloat(i) * 3.6 * u + (fallen ? (i % 3 == 0 ? -14 : i % 3 == 1 ? 10 : 4) * u : 0),
                            y: fallen ? height * 1.1 : -0.05 * height)
                    .opacity(fallen ? 0 : 1)
                    .animation(.timingCurve(0.3, 0.6, 0.6, 1, duration: [3.2, 2.7, 3.6, 3.2, 3.0][i % 5]).delay(Double(i) * 0.07), value: fallen)
            }
        }
        .onAppear { fallen = true }
    }
}
