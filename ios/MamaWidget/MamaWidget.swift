import AppIntents
import WidgetKit
import SwiftUI

// MARK: - Widget Locale

private var widgetBundle: Bundle {
    let lang = SharedStore.appLanguage
    guard !lang.isEmpty,
          let path = Bundle.main.path(forResource: lang, ofType: "lproj"),
          let bundle = Bundle(path: path) else {
        return .main
    }
    return bundle
}

private func localized(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: widgetBundle)
}

// MARK: - Palette

private struct WidgetPalette {
    let dark: Bool

    private func pick(_ light: UInt32, _ night: UInt32) -> Color {
        let hex = dark ? night : light
        return Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    var ink: Color { pick(0x33291F, 0xE8E6E1) }
    var inkSecondary: Color { pick(0x7A6F62, 0x9BA0A8) }
    var background: Color { pick(0xF5F0E7, 0x0F1115) }
    var backgroundLift: Color { pick(0xFFFCF5, 0x181C22) }
    var card: Color { pick(0xFFFFFF, 0x20242C) }
    var leaf: Color { pick(0x3F7A4E, 0x6FA97E) }
    var honey: Color { pick(0x9A6410, 0xC99B3F) }
    var honeyBright: Color { pick(0xB8791A, 0xD9B268) }
    var cherry: Color { pick(0x8E3A4C, 0xCF7E79) }
    var hairline: Color { pick(0xE2D9C7, 0x2B313A) }
}

// MARK: - Entry

struct MamaEntry: TimelineEntry, Sendable {
    let date: Date
    let snapshot: WidgetSnapshot?
    var parentId: String?
}

// MARK: - Provider

struct Provider: AppIntentTimelineProvider {
    func placeholder(in _: Context) -> MamaEntry {
        entries(SharedStore.cachedSnapshot, from: .now)[0]
    }

    func snapshot(for configuration: SelectParent, in _: Context) async -> MamaEntry {
        entries(SharedStore.cachedSnapshot, from: .now, parentId: configuration.parent?.id)[0]
    }

    func timeline(for configuration: SelectParent, in _: Context) async -> Timeline<MamaEntry> {
        let cached = await fetch() ?? SharedStore.cachedSnapshot
        let now = Date.now
        return Timeline(
            entries: entries(cached, from: now, parentId: configuration.parent?.id),
            policy: .after(now.addingTimeInterval(20 * 60))
        )
    }

    private func entries(_ cached: CachedSnapshot?, from now: Date, parentId: String? = nil) -> [MamaEntry] {
        guard let cached, let snapshot = cached.snapshot else {
            return [MamaEntry(date: now, snapshot: nil, parentId: parentId)]
        }
        let moments = [now] + snapshot.changes(after: now, receivedAt: cached.receivedAt)
        return moments.map { moment in
            MamaEntry(
                date: moment,
                snapshot: snapshot.moved(to: moment, receivedAt: cached.receivedAt),
                parentId: parentId
            )
        }
    }

    private func fetch() async -> CachedSnapshot? {
        let base = SharedStore.supabaseURL
        let key = SharedStore.supabaseAnonKey
        let token = SharedStore.familyToken
        guard !base.isEmpty, !key.isEmpty, !token.isEmpty,
              let url = URL(string: "\(base)/rest/v1/rpc/app_snapshot") else { return nil }

        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONEncoder().encode(["p_app_token": token])

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              WidgetSnapshot.decode(data) != nil else { return nil }
        let cached = CachedSnapshot(data: data, receivedAt: .now)
        SharedStore.cachedSnapshot = cached
        return cached
    }
}

// MARK: - View

struct MamaWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    var entry: MamaEntry

    private var palette: WidgetPalette { WidgetPalette(dark: isDark) }

    private var isDark: Bool {
        switch SharedStore.appTheme {
        case "dark": true
        case "light": false
        default: scheme == .dark
        }
    }
    private var compact: Bool { family == .systemSmall }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                let members = snapshot.members
                if !compact, entry.parentId == nil, members.count > 1 {
                    family(members)
                } else {
                    content(snapshot.member(id: entry.parentId))
                }
            } else {
                empty
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [palette.backgroundLift, palette.background],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    // MARK: - Content

    private func content(_ member: WidgetSnapshot.Member) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(member)

            Text(statusWord(member.status.state))
                .font(.system(size: compact ? 22 : 26, weight: .semibold, design: .serif))
                .foregroundStyle(statusColor(member.status.state))
                .minimumScaleFactor(0.6)
                .lineLimit(compact && member.status.state == "no_data" ? 2 : 1)
                .padding(.top, compact ? 3 : 4)

            secondLine(member)

            Spacer(minLength: compact ? 9 : 6)

            if let week = member.week, !week.isEmpty {
                weekStrip(week)
            } else {
                SignalScene(palette: palette, compact: compact)
                    .frame(height: compact ? 26 : 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Family

    private func family(_ members: [WidgetSnapshot.Member]) -> some View {
        let ordered = members.sorted { rank($0.status.state) < rank($1.status.state) }
        let shown = Array(ordered.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(localized("widget.family").uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
                BrandGlyph(palette: palette)
                    .frame(width: 22, height: 15)
            }
            .padding(.bottom, 2)

            Spacer(minLength: 0)

            ForEach(Array(shown.enumerated()), id: \.offset) { index, member in
                if index > 0 {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 1)
                }
                familyRow(member)
            }

            if ordered.count > shown.count {
                Text(localized("widget.more"))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.top, 3)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func familyRow(_ member: WidgetSnapshot.Member) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor(member.status.state))
                .frame(width: 8, height: 8)
            Text(member.parent.displayName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(rowDetail(member))
                .font(.system(size: 11.5))
                .foregroundStyle(member.status.state == "ok" ? palette.inkSecondary : statusColor(member.status.state))
                .lineLimit(1)
        }
        .padding(.vertical, 7)
    }

    private func rowDetail(_ member: WidgetSnapshot.Member) -> String {
        if member.status.state == "ok", let at = member.status.at {
            var style = Date.FormatStyle(date: .omitted, time: .shortened).locale(widgetLocale)
            if let zone = TimeZone(identifier: member.parent.timezone) {
                style.timeZone = zone
            }
            return at.formatted(style)
        }
        return statusWord(member.status.state)
    }

    private func rank(_ state: String) -> Int {
        switch state {
        case "not_ok": 0
        case "quiet": 1
        case "reminded": 2
        case "blocked": 3
        case "no_data": 4
        case "waiting_parent": 5
        case "still_morning": 6
        case "ok": 7
        case "paused": 8
        default: 9
        }
    }

    private func header(_ member: WidgetSnapshot.Member) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(who(member).uppercased())
                .font(.system(size: compact ? 9.5 : 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            BrandGlyph(palette: palette)
                .frame(width: 22, height: 15)
        }
    }

    private func secondLine(_ member: WidgetSnapshot.Member) -> some View {
        let streak = member.streak ?? 0
        return HStack(spacing: 7) {
            if member.status.state == "ok" {
                Text(timeText(member))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                if streak >= 2 {
                    HStack(spacing: 3) {
                        Image(systemName: "sparkle").font(.system(size: 8.5))
                        Text("\(streak)").font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(palette.honey)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(palette.honeyBright.opacity(0.15), in: .capsule)
                }
            } else if let quote = member.status.quote, !quote.isEmpty, !compact {
                Text("«\(quote)»")
                    .font(.system(size: 13, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.cherry)
                    .lineLimit(1)
            } else {
                Text(detailLine(member))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.top, 3)
    }

    // MARK: - Week

    private func weekStrip(_ week: [WidgetSnapshot.WeekDay]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                VStack(spacing: compact ? 4 : 5) {
                    Text(weekdayLetter(day.date))
                        .font(.system(size: compact ? 8.5 : 9.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary.opacity(index == week.count - 1 ? 1 : 0.7))
                    Circle()
                        .fill(markColor(day.mark))
                        .frame(width: compact ? 7 : 8, height: compact ? 7 : 8)
                        .overlay {
                            if day.mark == "pending" {
                                Circle().strokeBorder(palette.honeyBright.opacity(0.7), lineWidth: 1.2)
                            }
                        }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background {
                    if index == week.count - 1 {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(palette.honeyBright.opacity(0.13))
                    }
                }
            }
        }
        .padding(.top, 2)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 1)
                .padding(.horizontal, 2)
                .offset(y: -6)
        }
    }

    private func weekdayLetter(_ iso: String) -> String {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM-dd"
        parser.locale = Locale(identifier: "en_US_POSIX")
        guard let date = parser.date(from: iso) else { return "" }
        let out = DateFormatter()
        out.locale = widgetLocale
        out.setLocalizedDateFormatFromTemplate("EEEEE")
        return out.string(from: date).lowercased()
    }

    private func markColor(_ mark: String) -> Color {
        switch mark {
        case "ok": palette.leaf
        case "alert": palette.cherry
        case "pending": palette.honeyBright.opacity(0.001)
        default: palette.inkSecondary.opacity(0.28)
        }
    }

    // MARK: - Empty

    private var empty: some View {
        VStack(alignment: .leading, spacing: 5) {
            BrandGlyph(palette: palette)
                .frame(width: 26, height: 18)
            Text(localized("widget.displayName"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.ink)
            Text(localized("widget.openApp"))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Text

    private func who(_ member: WidgetSnapshot.Member) -> String {
        if compact { return member.parent.displayName }
        let city = member.parent.city.map { " · \($0)" } ?? ""
        return member.parent.displayName + city
    }

    private func statusWord(_ state: String) -> String {
        switch state {
        case "ok": localized("status.allGood")
        case "not_ok": localized("widget.notOk")
        case "quiet": localized("status.quiet")
        case "reminded": localized("status.reminded")
        case "paused": localized("status.paused")
        case "blocked": localized("status.blocked")
        case "archived": localized("status.archived")
        case "waiting_parent": localized("waiting.title")
        case "no_data": localized("status.noData")
        default: localized("status.stillMorning")
        }
    }

    private func statusColor(_ state: String) -> Color {
        switch state {
        case "ok": palette.leaf
        case "not_ok", "reminded", "blocked": palette.honey
        case "no_data": palette.inkSecondary
        default: palette.ink
        }
    }

    private func detailLine(_ member: WidgetSnapshot.Member) -> String {
        var style = Date.FormatStyle.dateTime.day().month().locale(widgetLocale)
        if let zone = TimeZone(identifier: member.parent.timezone) {
            style.timeZone = zone
        }
        return entry.date.formatted(style)
    }

    private func timeText(_ member: WidgetSnapshot.Member) -> String {
        guard let at = member.status.at else { return "" }
        var style = Date.FormatStyle(date: .omitted, time: .shortened).locale(widgetLocale)
        if let zone = TimeZone(identifier: member.parent.timezone) {
            style.timeZone = zone
        }
        return at.formatted(style)
    }

    private var widgetLocale: Locale {
        let lang = SharedStore.appLanguage
        return lang.isEmpty ? .autoupdatingCurrent : Locale(identifier: lang)
    }
}

// MARK: - Brand Glyph

private struct BrandGlyph: View {
    let palette: WidgetPalette

    var body: some View {
        Canvas { context, size in
            let radius = size.width * 0.42
            let center = CGPoint(x: size.width / 2, y: size.height * 0.96)
            let start = Angle.degrees(202)
            let end = Angle.degrees(-22)

            var arc = Path()
            arc.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
            context.stroke(
                arc,
                with: .color(palette.honeyBright.opacity(0.55)),
                style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [0.1, 3.4])
            )

            let sun = CGPoint(x: center.x, y: center.y - radius - size.height * 0.24)
            context.fill(
                Path(ellipseIn: CGRect(x: sun.x - 1.7, y: sun.y - 1.7, width: 3.4, height: 3.4)),
                with: .color(palette.honeyBright)
            )

            let mom = CGPoint(x: center.x + radius * cos(start.radians), y: center.y + radius * sin(start.radians))
            let child = CGPoint(x: center.x + radius * cos(end.radians), y: center.y + radius * sin(end.radians))
            context.fill(
                Path(ellipseIn: CGRect(x: mom.x - 2.6, y: mom.y - 2.6, width: 5.2, height: 5.2)),
                with: .color(palette.honeyBright)
            )
            context.fill(
                Path(ellipseIn: CGRect(x: child.x - 2.2, y: child.y - 2.2, width: 4.4, height: 4.4)),
                with: .color(palette.ink.opacity(0.75))
            )
        }
    }
}

// MARK: - Signal Scene

private struct SignalScene: View {
    let palette: WidgetPalette
    let compact: Bool

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let baseY = geo.size.height - 6

            ZStack {
                WidgetArc()
                    .stroke(
                        palette.honeyBright.opacity(0.55),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 4.6])
                    )
                    .frame(width: width - 12, height: compact ? 20 : 26)
                    .position(x: width / 2, y: baseY - (compact ? 10 : 13))

                Circle()
                    .fill(palette.honeyBright)
                    .frame(width: 8, height: 8)
                    .position(x: 6, y: baseY)

                Circle()
                    .fill(palette.ink)
                    .frame(width: 8, height: 8)
                    .position(x: width - 6, y: baseY)
            }
        }
    }
}

private struct WidgetArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.2)
        )
        return path
    }
}

// MARK: - Widget

@main
struct MamaWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "MamaWidget", intent: SelectParent.self, provider: Provider()) { entry in
            MamaWidgetView(entry: entry)
        }
        .configurationDisplayName(localized("widget.displayName"))
        .description(localized("widget.description"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
