// Checks for Core.swift. Run with: bash test.sh
import Foundation
NSTimeZone.default = TimeZone(identifier: "UTC")!
let now=ISO8601DateFormatter().date(from:"2026-12-22T19:38:00Z")!
var bad=0
func eq<T:Equatable>(_ n:String,_ a:T,_ b:T){ if a != b {bad+=1}; print(a==b ? "ok  ":"FAIL",n,a==b ? "":"got \(a) want \(b)") }
func rep(_ s:Int?,_ w:Int,_ f:Int?,_ sa:String="2026-12-22T23:29:59.7Z",_ wa:String="2026-12-25T18:59:59.123456+00:00")->Limits{
 var l:[String]=[]; if let s {l.append("{\"kind\":\"session\",\"percent\":\(s),\"resets_at\":\"\(sa)\",\"scope\":null}")}
 l.append("{\"kind\":\"weekly_all\",\"percent\":\(w),\"resets_at\":\"\(wa)\"}")
 l.append("{\"kind\":\"weekly_scoped\",\"percent\":3,\"resets_at\":\"\(wa)\",\"scope\":{\"model\":{\"display_name\":\"Opus\"}}}")
 if let f {l.append("{\"kind\":\"weekly_scoped\",\"percent\":\(f),\"resets_at\":\"\(wa)\",\"scope\":{\"model\":{\"display_name\":\"Fable\"}}}")}
 return parseUsage("{\"type\":\"system\"}\n{\"type\":\"assistant\",\"usage_report\":{\"rate_limits\":{\"limits\":[\(l.joined(separator:","))]}}}\n{\"type\":\"result\"}") ?? [:] }
let y=rep(10,6,10)
eq("percentages",Key.allCases.map{y[$0]!.pct},[10,6,10]); eq("session time",when(y[.session]!.at!,now:now),"11:30 PM"); eq("week time",when(y[.fable]!.at!,now:now),"Fri 7 PM")
eq("on track",verdict(y,now:now).text,"On track")
eq("fast",verdict(rep(35,20,72),now:now).text,"At this pace, Session runs out 9:45 PM")
eq("used up",verdict(rep(100,40,60),now:now).text,"Session is used up until 11:30 PM")
eq("late 88%",verdict(rep(20,69,88,"2026-12-22T23:38:00Z","2026-12-23T03:38:00Z"),now:now).text,"On track")
eq("no session",rep(nil,6,10)[.session]==nil,true)
eq("closest", closest(rep(35,20,72), now: now), .session); eq("closest when all is well", closest(rep(10,6,16), now: now), .fable); eq("closest of nothing", closest([:], now: now), nil)
eq("next, running out", next(.session, rep(35,20,72)[.session], now: now), "Runs out 9:45 PM"); eq("next, fine", next(.fable, y[.fable], now: now), "Resets Fri 7 PM")
eq("null limits",parseUsage("{\"usage_report\":{\"rate_limits\":null}}")==nil,true); eq("garbage",parseUsage("\"usage_report\" {")==nil,true)
eq("signed out",isSignedOut("{\n \"loggedIn\": false\n}"),true); eq("signed in",isSignedOut("{\"loggedIn\":true}"),false); eq("no answer",isSignedOut(""),false)
var seen:Seen?; var log:[String]=[]
for (p,a) in [(20,0.0),(35,0),(60,0),(100,0),(100,0),(4,5),(5,5)] { let at=y[.session]!.at!.addingTimeInterval(a*3600); let r=alert(.session,Limit(pct:p,at:at),seen:seen,now:now); if let b=r.body{log.append(b)}; seen=Seen(pct:p,at:at,told:r.told) }
eq("alerts",log,["At this pace, Session runs out 9:45 PM. It resets 11:30 PM.","Session is used up until 11:30 PM.","Session has reset. You're at 4%."])
eq("newer", isNewer("1.10.0", than: "1.9.2"), true); eq("same", isNewer("1.0.0", than: "1.0.0"), false); eq("older", isNewer("1.0.0", than: "1.0.1"), false)
eq("odd version", isNewer("banana", than: "1.0.0"), false); eq("no version yet", isNewer("", than: "1.0.0"), false)
let shared = Reading(limits: y, at: now), place = FileManager.default.temporaryDirectory.appendingPathComponent("limits-\(UUID().uuidString)/reading.json")
eq("nothing shared yet", Reading.load(from: place), nil); eq("shares", shared.save(to: place), true); eq("reads it back", Reading.load(from: place), shared)
eq("recent", shared.isOld(now.addingTimeInterval(1800)), false); eq("not read for an hour", shared.isOld(now.addingTimeInterval(3700)), true)
eq("reset since", Reading(limits: y, at: y[.session]!.at!).isOld(y[.session]!.at!.addingTimeInterval(600)), true)
func timed(_ script: String, _ timeout: Double) async -> (output: String, code: Int32, seconds: Double) {
    let start = Date(), result = await ClaudeCode.run("/bin/sh", ["-c", script], timeout: timeout)
    return (result.output, result.code, Date().timeIntervalSince(start))
}
let plain = await timed("echo hello", 10); eq("runs", plain.output, "hello\n"); eq("code", plain.code, 0)
let large = await timed("head -c 3000000 /dev/zero | tr '\\0' x", 20); eq("long output", large.output.count, 3_000_000)
let leaves = await timed("sleep 20 & echo hello", 10); eq("something left running", leaves.output, "hello\n")
#if os(macOS)
eq("comes back soon", leaves.seconds < 4, true)
#else
eq("comes back in the end", leaves.seconds < 16, true) // Swift on Linux counts the leftover as still running
#endif

let stuck = await timed("echo hello; exec sleep 20", 1); eq("stuck", stuck.output, "hello\n"); eq("gives up", stuck.seconds < 6, true)
let stubborn = await timed("trap '' TERM; while true; do sleep 1; done", 1); eq("ignores being asked to stop", stubborn.seconds < 8, true)
let absent = await ClaudeCode.run("/nowhere/claude", [], timeout: 5); eq("not there", absent.code, 127)
print(bad == 0 ? "All passed" : "\(bad) failed")
exit(bad == 0 ? 0 : 1)
