import Foundation
import Darwin

func check(_ value: Bool, _ name: String) {
    guard value else { print(name + "=FAIL"); exit(1) }; print(name + "=PASS")
}
let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("FnMacDiagnosticTest-" + UUID().uuidString + ".noindex")
try fm.createDirectory(at: root, withIntermediateDirectories: false)
defer { try? fm.removeItem(at: root) }
check(DiagnosticMetrics.usage(getpid()) != nil, "NATIVE_PROCESS_COUNTERS")
let measuredStart=DiagnosticMetrics.usage(getpid())!, measuredTime=ProcessInfo.processInfo.systemUptime
var accumulator=0.0
while ProcessInfo.processInfo.systemUptime-measuredTime<0.12 { accumulator+=sqrt(ProcessInfo.processInfo.systemUptime) }
let measuredEnd=DiagnosticMetrics.usage(getpid())!
let calibrated=DiagnosticMetrics.process(.init(pid:getpid(),role:"monitor"),value:measuredEnd,previous:measuredStart,seconds:ProcessInfo.processInfo.systemUptime-measuredTime)
let measuredCPU=calibrated["cpu_percent_one_core"] as! Double
check(measuredCPU>10 && measuredCPU<200 && accumulator>0,"NATIVE_CPU_UNITS_CALIBRATED")
let metricStart=ProcessInfo.processInfo.systemUptime
for _ in 0..<200 { _=DiagnosticMetrics.usage(getpid());_=DiagnosticMetrics.system() }
let microseconds=(ProcessInfo.processInfo.systemUptime-metricStart)/200*1e6
print(String(format:"METRIC_COLLECTION_MEAN_MICROSECONDS=%.1f",microseconds))
let system = DiagnosticMetrics.system()
check(system["thermal_state"] != nil && system["swap_used_bytes"] != nil && system["system_compressions"] != nil, "NATIVE_SYSTEM_COUNTERS")
var first = rusage_info_v2(), second = rusage_info_v2()
first.ri_proc_start_abstime=1; first.ri_user_time=10; first.ri_diskio_bytesread=100
second.ri_proc_start_abstime=1; second.ri_user_time=UInt64(2_000_000_000/DiagnosticMetrics.nanosecondsPerTick!)+10; second.ri_diskio_bytesread=164
let calculated=DiagnosticMetrics.process(.init(pid:1,role:"game"),value:second,previous:first,seconds:2)
check(abs((calculated["cpu_percent_one_core"] as? Double ?? 0)-100)<0.00001 && calculated["disk_read_bytes"] as? UInt64 == 64, "INTERVAL_CPU_AND_DISK_DELTAS")
second.ri_proc_start_abstime=2
check(DiagnosticMetrics.process(.init(pid:1,role:"game"),value:second,previous:first,seconds:2)["cpu_percent_one_core"] == nil, "PID_REUSE_CANNOT_INVENT_A_SPIKE")
check(DiagnosticMetrics.delta(1,100) == 0, "COUNTER_RESET_DOES_NOT_UNDERFLOW")
let stack="""
User: PRIVATE_USER /Users/PRIVATE_USER
Call graph:
  4 mach_msg_trap
  3 MTLCommandBuffer presentDrawable
  2 PipelineCompile Shader
  1 AsyncLoading PakFile pread
  1 Security SecItemCopyMatching PRIVATE_TOKEN
Binary Images:
  NOT_A_STACK shader keychain /PRIVATE_PATH
"""
let categories=DiagnosticStack.categories(stack)
check(categories["gpu_present"]==1 && categories["shader_compile"]==1 && categories["asset_io"]==1 && categories["keychain"]==1, "STACK_CATEGORIES_WITHOUT_RAW_TEXT")
let exported=String(decoding:try JSONSerialization.data(withJSONObject:categories),as:UTF8.self)
check(!exported.contains("PRIVATE") && categories["network"]==nil, "STACK_EXPORT_OMITS_PATHS_AND_TOKENS")
let lifecycle=root.appendingPathComponent("Startup.log")
let now=Date().timeIntervalSince1970
try "\(now) PID=42 BROKER_READY PRIVATE_TOKEN\n\(now) PID=99 BROKER_FAILED\n\(now-10) PID=42 BOOTSTRAP_START\n\(now) PID=42 PRIVATE_TOKEN\n".write(to:lifecycle,atomically:true,encoding:.utf8)
let events=GameDiagnostics.lifecycleEvents(lifecycle,since:now-1,pids:[42])
check(events.count==1 && events[0]["code"] as? String == "BROKER_READY", "LIFECYCLE_ALLOWLIST_TIME_AND_PROCESS_FILTER")
let link=root.appendingPathComponent("link");try fm.createSymbolicLink(at:link,withDestinationURL:lifecycle)
check(GameDiagnostics.lifecycleEvents(link,since:0,pids:[42]).isEmpty,"LIFECYCLE_SYMLINK_REJECTED")
var done=false, updates=0
let capture=try GameDiagnostics(parent:root,metadata:["test":true],targets:{[.init(pid:getpid(),role:"game")]},notify:{finished,_ in if finished {done=true};updates+=1})
check((try fm.contentsOfDirectory(atPath:capture.directory.path)).count==1 && updates==0,"CAPTURE_INACTIVE_UNTIL_START")
capture.start()
RunLoop.current.run(until:Date().addingTimeInterval(2.3))
capture.markStutter() // This PID belongs to the synthetic test process, not Fortnite.
capture.stop();capture.stop()
RunLoop.current.run(until:Date().addingTimeInterval(0.05))
let timeline=try String(contentsOf:capture.directory.appendingPathComponent("timeline.jsonl"),encoding:.utf8)
let records=try timeline.split(separator:"\n").map{try JSONSerialization.jsonObject(with:Data($0.utf8)) as! [String:Any]}
check(records.filter{$0["type"] as? String=="sample"}.count==2,"TWO_SECOND_RATE_NO_CONTINUOUS_SPAM")
check(done && records.filter{$0["type"] as? String=="finished"}.count==1,"STOP_SAVES_ONCE")
let summary=try String(contentsOf:capture.directory.appendingPathComponent("REPORT.txt"),encoding:.utf8)
check(summary.contains("user_stopped") && summary.contains("not establish a root cause"),"SUMMARY_DISTINGUISHES_EVIDENCE_FROM_CAUSE")
for name in ["timeline.jsonl","REPORT.txt"] {
 let mode=(try fm.attributesOfItem(atPath:capture.directory.appendingPathComponent(name).path)[.posixPermissions] as! NSNumber).intValue
 check(mode==0o600,"PRIVATE_FILE_"+name)
}
check((try Data(contentsOf:capture.directory.appendingPathComponent("timeline.jsonl"))).count<GameDiagnostics.maximumBytes,"BOUNDED_TIMELINE")
let stoppedBytes=try Data(contentsOf:capture.directory.appendingPathComponent("timeline.jsonl"))
RunLoop.current.run(until:Date().addingTimeInterval(2.1))
check(try Data(contentsOf:capture.directory.appendingPathComponent("timeline.jsonl"))==stoppedBytes,"STOP_CANCELS_TIMER")
// The real sampler is run only on a synthetic child owned by this test.
let child=Process();child.executableURL=URL(fileURLWithPath:"/bin/sleep");child.arguments=["6"]
try child.run()
let sampled=DiagnosticStack.capture(pid:child.processIdentifier,expectedStart:DiagnosticMetrics.usage(child.processIdentifier)!.ri_proc_start_abstime)
child.terminate();child.waitUntilExit()
check(["captured","unavailable"].contains(sampled["status"] as? String ?? ""),"REAL_CHILD_SAMPLER_FINISHES_OR_REPORTS_UNAVAILABLE")
check(!String(describing:sampled).contains("/Users/"),"REAL_STACK_EXPORT_IS_CATEGORY_ONLY")
print("GAME_DIAGNOSTICS_TESTS=PASS")
