import Foundation
import Darwin

let parent=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let child=Process();child.executableURL=URL(fileURLWithPath:"/bin/sleep");child.arguments=["7"]
try child.run()
var finished=false
let capture=try GameDiagnostics(parent:parent,metadata:["fixture":"synthetic sleep process; not Fortnite"],targets:{
    child.isRunning ? [.init(pid:child.processIdentifier,role:"game")] : []
},notify:{done,_ in if done {finished=true}})
capture.start()
DispatchQueue.main.asyncAfter(deadline:.now()+0.7){capture.markStutter()}
let end=Date().addingTimeInterval(14)
while !finished && Date()<end {RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
capture.stop()
if child.isRunning {child.terminate()};child.waitUntilExit()
let data=try Data(contentsOf:capture.directory.appendingPathComponent("timeline.jsonl"))
let records=try String(decoding:data,as:UTF8.self).split(separator:"\n").map{try JSONSerialization.jsonObject(with:Data($0.utf8)) as! [String:Any]}
guard finished, records.contains(where:{$0["type"] as? String=="finished" && $0["reason"] as? String=="game_exit_detected"}),
      records.contains(where:{$0["type"] as? String=="stack_categories"}),
      records.filter({$0["type"] as? String=="sample"}).count>=3 else {print("DIAGNOSTIC_SCENARIO=FAIL");exit(1)}
let stack=records.first{$0["type"] as? String=="stack_categories"}!["result"] as! [String:Any]
print("MARKED_STACK_STATUS="+(stack["status"] as? String ?? "unknown"))
print("AUTO_STOP_AFTER_GAME_EXIT=PASS")
print("DIAGNOSTIC_SCENARIO_REPORT="+capture.directory.path)
print("DIAGNOSTIC_SCENARIO=PASS")
