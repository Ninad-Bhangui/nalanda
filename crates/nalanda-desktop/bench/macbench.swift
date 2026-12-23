// Paired benchmark of two desktop apps on macOS.
// usage: macbench ROUNDS SHOTDIR NAME=PATH NAME=PATH   (env HOME and NALANDA_LIBRARY are passed on). Round 0 is a discarded warm-up.
import Foundation
import CoreGraphics
import AppKit
import ScreenCaptureKit
import CoreMedia

var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
func ms(_ ticks: UInt64) -> Double { Double(ticks) * Double(tb.numer) / Double(tb.denom) / 1e6 }
func now() -> Double { ms(mach_absolute_time()) }
func nap(_ s: Double) { usleep(useconds_t(s * 1e6)) }
struct Use { var cpu = 0.0, rss = 0.0, foot = 0.0 }
func use(_ pid: pid_t) -> Use {
    var i = rusage_info_v4()
    let r = withUnsafeMutablePointer(to: &i) { p in p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) } }
    precondition(r == 0, "rusage failed: app died?")
    return Use(cpu: ms(i.ri_user_time + i.ri_system_time), rss: Double(i.ri_resident_size) / 1048576, foot: Double(i.ri_phys_footprint) / 1048576)
}
// Watches the screen: when the app's cream background and its covers first show, and how many changed frames arrive.
final class Eye: NSObject, SCStreamOutput {
    var stream: SCStream!; let q = DispatchQueue(label: "eye")
    var paint: Double?, covers: Double?, frames = 0
    func start() {
        let done = DispatchSemaphore(value: 0)
        Task {
            let c = try! await SCShareableContent.current
            let conf = SCStreamConfiguration(); conf.width = 320; conf.height = 200; conf.minimumFrameInterval = CMTime(value: 1, timescale: 120)
            conf.pixelFormat = kCVPixelFormatType_32BGRA; conf.showsCursor = false; conf.queueDepth = 8
            stream = SCStream(filter: SCContentFilter(display: c.displays[0], excludingWindows: []), configuration: conf, delegate: nil)
            try! stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: q)
            try! await stream.startCapture(); done.signal()
        }
        done.wait(); nap(0.7)
        q.sync { paint = nil; covers = nil; frames = 0 }
    }
    func stop() { let d = DispatchSemaphore(value: 0); Task { try? await stream.stopCapture(); d.signal() }; d.wait() }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of t: SCStreamOutputType) {
        guard let a = (CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let st = a[.status] as? Int, st == SCFrameStatus.complete.rawValue, let px = b.imageBuffer else { return }
        frames += 1
        if covers != nil { return }
        let at = (a[.displayTime] as? UInt64).map(ms) ?? now()
        CVPixelBufferLockBaseAddress(px, .readOnly); defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
        let p = CVPixelBufferGetBaseAddress(px)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(px)
        var cream = 0, vivid = 0
        for y in 0..<200 { for x in 0..<320 {
            let o = y * row + x * 4, bl = Int(p[o]), g = Int(p[o + 1]), r = Int(p[o + 2])
            if r > 225 && r - bl >= 4 && r - bl < 40 { cream += 1 }
            if max(r, g, bl) - min(r, g, bl) > 70 { vivid += 1 }
        } }
        if paint == nil && cream > 16000 { paint = at }
        if vivid > 9000 { covers = at }
    }
}
func onscreen(_ pid: pid_t) -> Bool {
    (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as! [[String: Any]]).contains {
        ($0[kCGWindowOwnerPID as String] as? Int32) == pid && (($0[kCGWindowBounds as String] as? [String: Double])?["Width"] ?? 0) > 500 }
}
func scroll(_ points: Int) {
    var sent = 0
    for i in 1...240 {
        let want = points * i / 240
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(-(want - sent)), wheel2: 0, wheel3: 0)!.post(tap: .cghidEventTap)
        sent = want; nap(4.0 / 240)
    }
    nap(1.5)
}
func move(_ x: Double, _ y: Double) { CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)!.post(tap: .cghidEventTap); nap(0.1) }
func shot(_ f: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", f]; try! p.run(); p.waitUntilExit() }

func run(_ path: String, _ tag: String?) -> [String: Double] {
    move(5, 790)
    let eye = Eye(); eye.start()
    let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    let t0 = now(); try! p.run(); let pid = p.processIdentifier
    var out: [String: Double] = [:]
    while !onscreen(pid) { nap(0.002); precondition(now() - t0 < 30000) }
    out["window_ms"] = now() - t0
    while eye.q.sync(execute: { eye.covers }) == nil { nap(0.01); if now() - t0 > 15000 { shot("fail.png"); fatalError("covers never seen, paint=\(String(describing: eye.paint))") } }
    out["paint_ms"] = eye.q.sync { eye.paint! } - t0; out["covers_ms"] = eye.q.sync { eye.covers! } - t0
    eye.stop()
    NSRunningApplication(processIdentifier: pid)?.activate()
    nap(4)
    var u = use(pid); out["foot_mb"] = u.foot; out["rss_mb"] = u.rss
    let c0 = u.cpu; nap(10); out["idle_cpu_ms"] = use(pid).cpu - c0
    move(600, 420); move(580, 400); nap(0.5)
    let c1 = use(pid).cpu; scroll(12000); u = use(pid)
    out["scroll_cpu_ms"] = u.cpu - c1; out["foot_after_mb"] = u.foot; out["rss_after_mb"] = u.rss
    if let tag { shot(tag) }
    let e2 = Eye(); e2.start(); scroll(-12000); e2.stop(); out["scroll_frames"] = Double(e2.frames)
    p.terminate(); p.waitUntilExit(); nap(1.5)
    return out
}
setvbuf(stdout, nil, _IOLBF, 0)
let a = CommandLine.arguments, rounds = Int(a[1])!, apps = a[3...].map { $0.split(separator: "=", maxSplits: 1).map(String.init) }
var all: [String: [[String: Double]]] = [:]
for i in 0...rounds {
    for app in (i % 2 == 1 ? apps : apps.reversed()) {
        let r = run(app[1], i == 1 ? "\(a[2])/end-\(app[0]).png" : nil)
        print(i == 0 ? "warmup" : "\(i)", app[0], r.sorted { $0.key < $1.key }.map { "\($0.key)=\(String(format: "%.1f", $0.value))" }.joined(separator: " "))
        if i > 0 { all[app[0], default: []].append(r) }
    }
}
for (n, rs) in all { for k in rs[0].keys.sorted() { let v = rs.map { $0[k]! }.sorted(); print("median", n, k, String(format: "%.1f (%.1f-%.1f)", v[v.count / 2], v[0], v[v.count - 1])) } }
try! JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: "\(a[2])/mac-bench-results.json"))
