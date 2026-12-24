// The part with no interface in it: reading Claude Code's report, working out pace, and deciding on alerts.
import Foundation

enum Key: String, CaseIterable, Codable {
    case session, week, fable
    var name: String { self == .session ? "Session" : self == .week ? "Week" : "Fable" }
    var length: TimeInterval { self == .session ? 5 * 3600 : 7 * 86400 }
}

struct Limit: Equatable, Codable {
    var pct: Int
    var at: Date?
}

typealias Limits = [Key: Limit]

// MARK: - Sharing with the desktop widget

/// The last numbers and when they were read. The app saves them and the widget, a separate program, reads them.
struct Reading: Codable, Equatable {
    var limits: Limits
    var at: Date

    /// Written out in full, since inside the widget "home" means the widget's own folder. Widget.entitlements lets it read this one.
    static let file = URL(fileURLWithPath: String(cString: getpwuid(getuid()).pointee.pw_dir))
        .appendingPathComponent("Library/Application Support/Limits/reading.json")

    static func load(from file: URL = file) -> Reading? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Reading.self, from: $0) }
    }

    func save(to file: URL = file) -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(self).write(to: file, options: .atomic)
            return true
        } catch { return false }
    }

    /// Too old to go by: Limits hasn't read for an hour, or a limit has reset since.
    func isOld(_ now: Date) -> Bool {
        now.timeIntervalSince(at) > 3600 || limits.values.contains { $0.at.map { now.timeIntervalSince($0) > 300 } ?? false }
    }
}

// MARK: - Reading the report

/// Claude Code's structured usage report (SDKUsageReport in the Agent SDK), one JSON object per line.
/// Rows are told apart by kind, never by wording, and a missing row stays missing: no number is ever filled in.
func parseUsage(_ output: String) -> Limits? {
    for line in output.split(separator: "\n") where line.contains("\"usage_report\"") {
        guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let report = json["usage_report"] as? [String: Any],
              let rates = report["rate_limits"] as? [String: Any],
              let rows = rates["limits"] as? [[String: Any]] else { continue }
        var found: Limits = [:]
        for row in rows {
            guard let kind = row["kind"] as? String, let percent = (row["percent"] as? NSNumber)?.doubleValue else { continue }
            let model = ((row["scope"] as? [String: Any])?["model"] as? [String: Any])?["display_name"] as? String ?? ""
            let key: Key
            switch kind {
            case "session": key = .session
            case "weekly_all": key = .week
            case "weekly_scoped" where model.lowercased().contains("fable"): key = .fable
            default: continue
            }
            if found[key] == nil {
                found[key] = Limit(pct: Int(min(100, max(0, percent)).rounded()), at: (row["resets_at"] as? String).flatMap(parseTime))
            }
        }
        if !found.isEmpty { return found }
    }
    return nil
}

/// An ISO 8601 time, with or without fractions of a second, to the nearest minute.
func parseTime(_ text: String) -> Date? {
    let whole = text.replacingOccurrences(of: "\\.\\d+", with: "", options: .regularExpression)
    guard let date = ISO8601DateFormatter().date(from: whole) else { return nil }
    return Date(timeIntervalSince1970: ((date.timeIntervalSince1970 + 0.5) / 60).rounded() * 60)
}

func isSignedOut(_ output: String) -> Bool {
    guard let from = output.firstIndex(of: "{"), let to = output.lastIndex(of: "}"), from < to,
          let json = try? JSONSerialization.jsonObject(with: Data(output[from...to].utf8)) as? [String: Any] else { return false }
    return json["loggedIn"] as? Bool == false
}

// MARK: - Pace

struct Pace {
    var passed: Double      // share of the window that has gone by, 0 to 1
    var runsOut: Date?      // when it runs out if use goes on at the same average rate, if that is before the reset
    var heading: Double?    // where it would be at the reset, in percent
}

func pace(_ key: Key, _ limit: Limit?, now: Date) -> Pace? {
    guard let limit, let at = limit.at, at > now else { return nil }
    let passed = min(1, max(0, 1 - at.timeIntervalSince(now) / key.length))
    let pct = Double(limit.pct)
    // Too early to tell: a burst in the first minutes says little about the rest of the window.
    if pct >= 100 || pct <= 0 || (passed < 0.15 && pct < 25) { return Pace(passed: passed) }
    let heading = pct / max(passed, 0.01)
    if heading <= 102 { return Pace(passed: passed, heading: heading) } // a hair over is still on pace
    let left = (100 - pct) / pct * passed * key.length
    let step: Double = key == .session ? 300 : 3600 // rounded, since this is an estimate
    let out = ((now.timeIntervalSince1970 + left) / step).rounded() * step
    return Pace(passed: passed, runsOut: min(at, max(now, Date(timeIntervalSince1970: out))), heading: heading)
}

enum Risk: Int { case fine, warm, hot }

func risk(_ key: Key, _ limit: Limit?, now: Date) -> Risk {
    guard let limit else { return .fine }
    if limit.pct >= 100 { return .hot }
    guard let rate = pace(key, limit, now: now) else { return limit.pct >= 90 ? .hot : limit.pct >= 75 ? .warm : .fine }
    return rate.runsOut == nil ? .fine : limit.pct >= 75 ? .hot : .warm
}

func verdict(_ limits: Limits, now: Date) -> (text: String, risk: Risk) {
    let out = Key.allCases.filter { (limits[$0]?.pct ?? 0) >= 100 }
    if let key = out.max(by: { (limits[$0]?.at ?? .distantPast) < (limits[$1]?.at ?? .distantPast) }) {
        let until = limits[key]?.at.map { " until \(when($0, now: now))" } ?? ""
        return ("\(key.name) is used up\(until)", .hot)
    }
    let soon = Key.allCases.compactMap { key in pace(key, limits[key], now: now)?.runsOut.map { (key: key, at: $0) } }.min { $0.at < $1.at }
    if let soon {
        return ("At this pace, \(soon.key.name) runs out \(when(soon.at, now: now))", risk(soon.key, limits[soon.key], now: now))
    }
    if let key = Key.allCases.first(where: { risk($0, limits[$0], now: now) != .fine }), let limit = limits[key] {
        return ("\(key.name) is at \(limit.pct)%", risk(key, limit, now: now))
    }
    return ("On track", .fine)
}

/// The limit to watch, the same one the verdict is about: used up, or first to run out, or else the fullest.
func closest(_ limits: Limits, now: Date) -> Key? {
    let keys = Key.allCases.filter { limits[$0] != nil }
    let out = keys.filter { (limits[$0]?.pct ?? 0) >= 100 }
    if let key = out.max(by: { (limits[$0]?.at ?? .distantPast) < (limits[$1]?.at ?? .distantPast) }) { return key }
    let soon = keys.compactMap { key in pace(key, limits[key], now: now)?.runsOut.map { (key: key, at: $0) } }
    return soon.min { $0.at < $1.at }?.key ?? keys.max { (limits[$0]?.pct ?? 0) < (limits[$1]?.pct ?? 0) }
}

/// What happens next to one limit: "Runs out Thu 1 PM" at this pace, or "Resets Sat 2 PM".
func next(_ key: Key, _ limit: Limit?, now: Date) -> String {
    if let out = pace(key, limit, now: now)?.runsOut { return "Runs out \(when(out, now: now))" }
    return limit?.at.map { "Resets \(when($0, now: now))" } ?? ""
}

// MARK: - Alerts

/// The previous reading of a limit, and how far its alerts got: 0 none, 1 on course to run out, 2 used up.
struct Seen: Codable, Equatable {
    var pct: Int
    var at: Date?
    var told: Int
}

/// What to say about a new reading, each thing once per window.
func alert(_ key: Key, _ limit: Limit, seen: Seen?, now: Date) -> (body: String?, told: Int) {
    let moved = limit.at.flatMap { at in seen?.at.map { at.timeIntervalSince($0) > 1800 } } ?? false
    let fresh = seen.map { limit.pct < $0.pct - 1 || moved } ?? false
    let told = fresh ? 0 : seen?.told ?? 0
    let rate = pace(key, limit, now: now)
    // Only a clear overshoot earns an interruption; the panel shows the closer calls.
    if limit.pct >= 100, told < 2 {
        return ("\(key.name) is used up\(limit.at.map { " until \(when($0, now: now))" } ?? "").", 2)
    }
    if limit.pct >= 30, told < 1, let rate, let out = rate.runsOut, (rate.heading ?? 0) >= 115, let at = limit.at {
        return ("At this pace, \(key.name) runs out \(when(out, now: now)). It resets \(when(at, now: now)).", 1)
    }
    if fresh, (seen?.told ?? 0) > 0 { return ("\(key.name) has reset. You're at \(limit.pct)%.", 0) }
    return (nil, told)
}

// MARK: - Words

/// "5:30 PM" today, "Fri 1 PM" on another day.
func when(_ date: Date, now: Date) -> String {
    let calendar = Calendar.current
    let time = DateFormatter()
    time.setLocalizedDateFormatFromTemplate(calendar.component(.minute, from: date) == 0 ? "j" : "jmm")
    // macOS puts a narrow no-break space before AM and PM; a plain one wraps and reads better here.
    let clock = time.string(from: date).replacingOccurrences(of: "\u{202F}", with: " ")
    if calendar.isDate(date, inSameDayAs: now) { return clock }
    let day = DateFormatter()
    day.setLocalizedDateFormatFromTemplate("EEE")
    return "\(day.string(from: date)) \(clock)"
}

// MARK: - Versions

func isNewer(_ version: String, than current: String) -> Bool {
    guard let new = numbers(version), let old = numbers(current) else { return false }
    return old.lexicographicallyPrecedes(new)
}

private func numbers(_ version: String) -> [Int]? {
    let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
    return parts.count == 3 && !parts.contains(nil) ? parts.compactMap { $0 } : nil
}
