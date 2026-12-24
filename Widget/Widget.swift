// The desktop widgets. They draw what the app last saved, and never ask for anything themselves.
import SwiftUI
import WidgetKit

#if !SNAPSHOT
@main
#endif
struct LimitsWidgets: WidgetBundle {
    var body: some Widget {
        BarsWidget()
        CirclesWidget()
        ClosestWidget()
    }
}

enum Layout { case bars, circles, closest }

struct BarsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Limits", provider: Provider()) { WidgetBody(entry: $0, layout: .bars) }
            .configurationDisplayName("Bars")
            .description("Each limit, with a line for how much of its time has passed.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct CirclesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Circles", provider: Provider()) { WidgetBody(entry: $0, layout: .circles) }
            .configurationDisplayName("Circles")
            .description("Each limit as a circle, with when it resets or runs out.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ClosestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Closest", provider: Provider()) { WidgetBody(entry: $0, layout: .closest) }
            .configurationDisplayName("Closest to its limit")
            .description("Only the limit to watch, nice and big.")
            .supportedFamilies([.systemSmall])
    }
}

struct Entry: TimelineEntry {
    var date: Date
    var reading: Reading?
}

struct Provider: TimelineProvider {
    /// For the widget gallery, before there are numbers of your own.
    private var example: Entry {
        let now = Date()
        return Entry(date: now, reading: Reading(limits: [
            .session: Limit(pct: 24, at: now.addingTimeInterval(3 * 3600)), .week: Limit(pct: 41, at: now.addingTimeInterval(70 * 3600)),
            .fable: Limit(pct: 38, at: now.addingTimeInterval(70 * 3600)),
        ], at: now))
    }

    func placeholder(in context: Context) -> Entry { example }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        let reading = Reading.load()
        completion(reading == nil && context.isPreview ? example : Entry(date: Date(), reading: reading))
    }

    /// The app asks for a new drawing when the numbers change. In between, these keep the lines and the wording right.
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date(), reading = Reading.load()
        completion(Timeline(entries: (0..<13).map { Entry(date: now.addingTimeInterval(Double($0) * 600), reading: reading) }, policy: .atEnd))
    }
}

struct WidgetBody: View {
    var entry: Entry
    var layout: Layout
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetView(entry: entry, layout: layout, wide: family == .systemMedium)
            .containerBackground(.background, for: .widget)
            .widgetURL(URL(string: "limits://open"))
    }
}

struct WidgetView: View {
    var entry: Entry
    var layout = Layout.bars
    var wide: Bool

    var body: some View {
        if let reading = entry.reading, !reading.limits.isEmpty {
            let old = reading.isOld(entry.date), keys = Key.allCases.filter { $0 != .fable || reading.limits[$0] != nil }
            if layout == .closest, let key = closest(reading.limits, now: entry.date) {
                ClosestView(key: key, limit: reading.limits[key], asOf: old ? asOf(reading) : nil, now: entry.date)
            } else if layout == .circles {
                VStack(spacing: 7) {
                    circles(reading, keys, old: old)
                    if old { Text(asOf(reading)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                }
            } else if wide {
                HStack(spacing: 22) {
                    bars(reading, keys, old: old, height: 84).frame(width: 146)
                    words(reading, keys, old: old)
                }
            } else {
                VStack(spacing: 8) {
                    bars(reading, keys, old: old, height: old ? 64 : 84)
                    if old { Text(asOf(reading)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
        } else {
            VStack(spacing: 6) {
                Text("No numbers yet").fontWeight(.semibold)
                Text("Click to open Limits").foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .multilineTextAlignment(.center)
        }
    }

    private func asOf(_ reading: Reading) -> String { "As of \(when(reading.at, now: entry.date))" }

    private func bars(_ reading: Reading, _ keys: [Key], old: Bool, height: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(keys, id: \.self) { WidgetColumn(key: $0, limit: reading.limits[$0], old: old, height: height, now: entry.date) }
        }
        .opacity(old ? 0.5 : 1)
    }

    /// Side by side when there is room, and otherwise one above the other.
    private func circles(_ reading: Reading, _ keys: [Key], old: Bool) -> some View {
        let stack = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 0)) : AnyLayout(VStackLayout(alignment: .leading, spacing: old ? 8 : 11))
        return stack {
            ForEach(keys, id: \.self) { WidgetCircle(key: $0, limit: reading.limits[$0], old: old, wide: wide, now: entry.date) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(old ? 0.5 : 1)
    }

    private func words(_ reading: Reading, _ keys: [Key], old: Bool) -> some View {
        let summary = verdict(reading.limits, now: entry.date)
        return VStack(alignment: .leading, spacing: 0) {
            Text(old ? asOf(reading) : summary.text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(old ? Color.secondary : summary.risk.tint)
                .lineLimit(3).minimumScaleFactor(0.85)
            Spacer(minLength: 8)
            Text("Resets").font(.system(size: 11)).foregroundStyle(.secondary).padding(.bottom, 3).opacity(old ? 0.6 : 1).accessibilityHidden(true)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 3) {
                ForEach(keys, id: \.self) { key in
                    if let at = reading.limits[key]?.at, at > entry.date {
                        GridRow {
                            Text(key.name).foregroundStyle(.secondary)
                            Text(when(at, now: entry.date)).fontWeight(.medium)
                        }
                    }
                }
            }
            .font(.system(size: 12))
            .lineLimit(1)
            .opacity(old ? 0.6 : 1)
            .accessibilityHidden(true) // the bars say this too
        }
        .frame(maxWidth: .infinity, maxHeight: 128, alignment: .leading) // as tall as the bars and their labels
    }
}

struct WidgetColumn: View {
    var key: Key
    var limit: Limit?
    var old: Bool
    var height: CGFloat
    var now: Date

    var body: some View {
        let rate = old ? nil : pace(key, limit, now: now), danger = old ? .fine : risk(key, limit, now: now)
        VStack(spacing: 0) {
            Text(limit.map { "\($0.pct)%" } ?? "–")
                .font(.system(size: 17, weight: .semibold)).monospacedDigit().foregroundStyle(danger.tint)
                .frame(height: 21) // the same for "100%", which is drawn smaller to fit
            Bar(pct: limit?.pct ?? 0, passed: rate?.passed, tint: danger.tint, width: 18, height: height)
                .padding(.top, 6)
                .padding(.bottom, 7)
            Name(key: key, danger: danger, size: 11)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(key, limit, now: now))
    }
}

struct WidgetCircle: View {
    var key: Key
    var limit: Limit?
    var old: Bool
    var wide: Bool
    var now: Date

    var body: some View {
        let rate = old ? nil : pace(key, limit, now: now), danger = old ? .fine : risk(key, limit, now: now)
        let size: CGFloat = wide ? (old ? 74 : 86) : (old ? 32 : 38)
        let ring = Ring(pct: limit?.pct ?? 0, passed: rate?.passed, tint: danger.tint, size: size, line: wide ? 8 : 4) {
            Text(limit.map { wide ? "\($0.pct)%" : "\($0.pct)" } ?? "–")
                .font(.system(size: wide ? 20 : 13, weight: .semibold)).monospacedDigit()
                .minimumScaleFactor(0.7)
                .padding(.horizontal, wide ? 11 : 6)
        }
        let detail = Text(old ? limit?.at.map { "Resets \(when($0, now: now))" } ?? "" : next(key, limit, now: now))
            .font(.system(size: 11)).foregroundStyle(rate?.runsOut == nil ? Color.secondary : danger.tint)
        Group {
            if wide {
                VStack(spacing: 0) {
                    ring.padding(.bottom, 8)
                    Name(key: key, danger: danger, size: 12)
                    detail.padding(.top, 1)
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: 9) {
                    ring
                    VStack(alignment: .leading, spacing: 1) {
                        Name(key: key, danger: danger, size: 12)
                        detail
                    }
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(key, limit, now: now))
    }
}

struct ClosestView: View {
    var key: Key
    var limit: Limit?
    var asOf: String?
    var now: Date

    var body: some View {
        let old = asOf != nil, rate = old ? nil : pace(key, limit, now: now), danger = old ? .fine : risk(key, limit, now: now)
        VStack(alignment: .leading, spacing: 0) {
            Name(key: key, danger: danger, size: 13)
            Spacer(minLength: 0)
            Text(limit.map { "\($0.pct)%" } ?? "–")
                .font(.system(size: 46, weight: .semibold)).monospacedDigit().foregroundStyle(danger.tint)
                .padding(.leading, -2)
                .opacity(old ? 0.5 : 1)
            Meter(pct: limit?.pct ?? 0, passed: rate?.passed, tint: danger.tint).padding(.top, 2).padding(.bottom, 12).opacity(old ? 0.5 : 1)
            Text(asOf ?? next(key, limit, now: now))
                .font(.system(size: 12, weight: .medium)).foregroundStyle(rate?.runsOut == nil ? Color.secondary : danger.tint)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(key, limit, now: now))
    }
}

/// macOS can draw widgets without color, so then a mark says that a limit is in trouble.
struct Name: View {
    var key: Key
    var danger: Risk
    var size: CGFloat
    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.accessibilityDifferentiateWithoutColor) private var marks

    var body: some View {
        HStack(spacing: 2) {
            if danger != .fine, marks || rendering != .fullColor { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: size - 3)) }
            Text(key.name).fontWeight(.medium)
        }
        .font(.system(size: size))
    }
}

private func spoken(_ key: Key, _ limit: Limit?, now: Date) -> String {
    guard let limit else { return "\(key.name): not reported" }
    return "\(key.name): \(limit.pct)% used, \(next(key, limit, now: now))"
}
