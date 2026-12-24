// The desktop widget. It draws what the app last saved, and never asks for anything itself.
import SwiftUI
import WidgetKit

#if !SNAPSHOT
@main
#endif
struct LimitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Limits", provider: Provider()) { entry in
            WidgetBody(entry: entry)
                .containerBackground(.background, for: .widget)
                .widgetURL(URL(string: "limits://open"))
        }
        .configurationDisplayName("Limits")
        .description("Your Claude limits, and whether you'll run out before they reset.")
        .supportedFamilies([.systemSmall, .systemMedium])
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
    @Environment(\.widgetFamily) private var family
    var body: some View { WidgetView(entry: entry, wide: family == .systemMedium) }
}

struct WidgetView: View {
    var entry: Entry
    var wide: Bool

    var body: some View {
        if let reading = entry.reading, !reading.limits.isEmpty {
            let old = reading.isOld(entry.date), keys = Key.allCases.filter { $0 != .fable || reading.limits[$0] != nil }
            if wide {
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
    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.accessibilityDifferentiateWithoutColor) private var marks

    var body: some View {
        let rate = old ? nil : pace(key, limit, now: now), danger = old ? .fine : risk(key, limit, now: now)
        VStack(spacing: 0) {
            Text(limit.map { "\($0.pct)%" } ?? "–")
                .font(.system(size: 17, weight: .semibold)).monospacedDigit().foregroundStyle(danger.tint)
                .frame(height: 21) // the same for "100%", which is drawn smaller to fit
            Bar(pct: limit?.pct ?? 0, passed: rate?.passed, tint: danger.tint, width: 18, height: height)
                .padding(.top, 6)
                .padding(.bottom, 7)
            HStack(spacing: 2) { // macOS can draw widgets without color, so a mark says it as well
                if danger != .fine, marks || rendering != .fullColor { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 8)) }
                Text(key.name).fontWeight(.medium)
            }
            .font(.system(size: 11))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(limit.map { limit in
            "\(key.name): \(limit.pct)% used" + (limit.at.map { ", resets \(when($0, now: now))" } ?? "")
        } ?? "\(key.name): not reported")
    }
}
