import SwiftUI

/// The year as a poster: the big numbers and the mix of sports, on the story's gradient. It ends the story and
/// is the picture you share. No places by name and no routes, so it doesn't say where you live. 1080 × 1350.
struct YearCard: View {
    let review: YearReview
    let countries: Int
    let format: Format

    static let size = CGSize(width: 540, height: 675)  // drawn at 2× → 1080 × 1350
    private static let ink = Color(hex: "#101218")

    var body: some View {
        let t = review.totals
        let stats = self.stats
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(review.isComplete ? "My year\nin sports" : "My year in\nsports so far")
                    .font(.system(size: 24, weight: .heavy))
                    .lineSpacing(2)
                Spacer()
                Text(String(review.year))
                    .font(.system(size: 112, weight: .heavy, design: .rounded).width(.condensed))
                    .tracking(-4)
                    .padding(.top, -14)
            }
            .padding(.bottom, 26)

            Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 30) {
                ForEach(Array(stride(from: 0, to: stats.count, by: 2)), id: \.self) { i in
                    GridRow {
                        stat(stats[i])
                        if i + 1 < stats.count { stat(stats[i + 1]) } else { Color.clear.gridCellUnsizedAxes([.horizontal, .vertical]) }
                    }
                }
            }

            Spacer(minLength: 20)

            if let top = review.sports.first {
                GeometryReader { g in
                    HStack(spacing: 3) {
                        ForEach(review.sports) { line in
                            Rectangle().fill(line.sport.color)
                                .frame(width: max(4, (g.size.width - CGFloat(review.sports.count - 1) * 3) * line.seconds / max(t.seconds, 1)))
                        }
                    }
                }
                .frame(height: 14)
                .clipShape(Capsule())
                .padding(3)
                .overlay(Capsule().strokeBorder(Self.ink, lineWidth: 2))
                Text("Mostly \(top.sport.label.lowercased())")
                    .font(.system(size: 20, weight: .heavy))
                    .padding(.top, 12)
            }

            HStack {
                Spacer()
                Label("Splits", systemImage: "figure.run.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .opacity(0.6)
            }
            .padding(.top, 14)
        }
        .foregroundStyle(Self.ink)
        .padding(36)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background {
            ZStack {
                LinearGradient(colors: [Color(hex: "#7cf29a"), Color(hex: "#3cc8ff"), Color(hex: "#c18cff")],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [.white.opacity(0.45), .clear], center: .topTrailing, startRadius: 0, endRadius: 260)
            }
        }
        .clipped()
    }

    private var stats: [(String, String)] {
        let t = review.totals
        var items: [(String, String)] = [("Activities", t.activities.formatted()), ("Active days", t.activeDays.formatted())]
        if t.distance > 0 { items.append(("Distance", format.distance(t.distance, decimals: 0))) }
        items.append(("Hours", Int((t.seconds / 3600).rounded()).formatted()))
        if t.climb >= 100 { items.append(("Climbed", format.elevation(t.climb))) }
        if countries > 1 { items.append(("Countries", countries.formatted())) }
        items.append(("Best streak", "\(review.streaks.longestDays) days"))
        return Array(items.prefix(6))
    }

    private func stat(_ item: (String, String)) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.0).font(.system(size: 15, weight: .bold)).opacity(0.7)
            Text(item.1).font(.system(size: 46, weight: .heavy, design: .rounded).width(.condensed))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @MainActor
    static func png(review: YearReview, countries: Int, format: Format) -> Data? {
        let renderer = ImageRenderer(content: YearCard(review: review, countries: countries, format: format))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }
}

/// Share, copy and save the poster. Used by the story's ending and the summary's Share button.
struct YearShareButtons: View {
    let review: YearReview
    let countries: Int
    @Environment(\.format) private var format
    @State private var file: URL?
    @State private var copied = false

    private var fileName: String { "My \(review.year) in sports.png" }

    var body: some View {
        HStack(spacing: 8) {
            if let file {
                ShareLink(item: file) { Label("Share…", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.borderedProminent)
            }
            Button {
                guard let png = YearCard.png(review: review, countries: countries, format: format) else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setData(png, forType: .png)
                copied = true
            } label: { Label(copied ? "Copied" : "Copy", systemImage: "doc.on.doc") }
            Button { save() } label: { Label("Save…", systemImage: "arrow.down.circle") }
        }
        .onAppear {
            guard let png = YearCard.png(review: review, countries: countries, format: format) else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            try? png.write(to: url)
            file = url
        }
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = fileName
        guard panel.runModal() == .OK, let url = panel.url,
              let png = YearCard.png(review: review, countries: countries, format: format) else { return }
        try? png.write(to: url)
    }
}

/// The poster with Share, Copy and Save, as a sheet.
struct YearShareSheet: View {
    let review: YearReview
    let countries: Int
    @Environment(\.format) private var format
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            YearCard(review: review, countries: countries, format: format)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .scaleEffect(0.8)
                .frame(width: YearCard.size.width * 0.8, height: YearCard.size.height * 0.8)
            Text("Only totals: no routes, and no places by name.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                YearShareButtons(review: review, countries: countries)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
    }
}

/// The story's last slide: confetti, the poster, and what to do next.
struct YearEnding: View {
    let review: YearReview
    let countries: Int
    let onReplay: () -> Void
    let onSummary: () -> Void
    @Environment(\.format) private var format
    @Environment(\.story) private var s

    var body: some View {
        let width = 88 * s.u
        let scale = width / YearCard.size.width
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            YearCard(review: review, countries: countries, format: format)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .scaleEffect(scale)
                .frame(width: YearCard.size.width * scale, height: YearCard.size.height * scale)
                .rotationEffect(.degrees(-1.5))
                .shadow(color: .black.opacity(0.4), radius: 20, y: 12)
                .rise(0)
            YearShareButtons(review: review, countries: countries).controlSize(.large).rise(1)
            HStack(spacing: 8) {
                Button { onSummary() } label: { Label("All the Numbers", systemImage: "list.bullet.rectangle") }
                Button { onReplay() } label: { Label("Watch Again", systemImage: "arrow.counterclockwise") }
            }
            .rise(2)
            Spacer(minLength: 0)
        }
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity)
    }
}
