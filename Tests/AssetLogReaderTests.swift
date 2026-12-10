import Foundation
import Darwin
func check(_ yes:Bool,_ n:String){print(n+"="+(yes ? "PASS":"FAIL"));if !yes{exit(1)}}
let fm=FileManager.default,tmp=fm.temporaryDirectory.appendingPathComponent("AssetLog-"+UUID().uuidString)
try fm.createDirectory(at:tmp,withIntermediateDirectories:false)
let url=tmp.appendingPathComponent("game.log"),reader=AssetLogReader(tmp.appendingPathComponent("game.log"))
func entry(_ s:String)->Data {Data(("InstallBundleSourceBPS: "+s+"\n").utf8)}
Task {
 do {
    try entry("OLD_PENDING").write(to:url)
    let a=try await reader.readBatch()
    check(a.lines.count==1,"FIRST_REQUEST_READ")
    try entry("FRESH").write(to:url,options:.atomic)
    let b=try await reader.readBatch()
    check(b.generation>a.generation && b.lines.count==1 && b.lines[0].contains("FRESH"),"ROTATION_READS_NEW_FILE")
    let writer=try FileHandle(forWritingTo:url)
    try writer.truncate(atOffset:0);try writer.close()
    let c=try await reader.readBatch()
    check(c.generation>b.generation && c.lines.isEmpty,"TRUNCATION_RESETS_BATCH")
    try Data("InstallBundleSourceBPS: PART".utf8).write(to:url)
    let partial=try await reader.readBatch()
    check(partial.lines.isEmpty,"PARTIAL_LINE_HELD")
    try fm.removeItem(at:url)
    let missing=try await reader.readBatch()
    check(missing.generation>partial.generation && missing.lines.isEmpty,"MISSING_LOG_DISCARDS_STALE_REQUESTS")
    try entry("NEW_AFTER_MISSING").write(to:url)
    let fresh=try await reader.readBatch()
    check(fresh.lines.count==1 && fresh.lines[0].contains("NEW_AFTER_MISSING") && !fresh.lines[0].contains("PART"),"OLD_PARTIAL_NEVER_COMBINED")
    // Same inode, bigger replacement, with a different header must also reset.
    let rewrite=try FileHandle(forWritingTo:url);try rewrite.seek(toOffset:0)
    try rewrite.write(contentsOf:entry("REWRITTEN_LONGER_THAN_PREVIOUS_REQUEST"));try rewrite.close()
    let same=try await reader.readBatch()
    check(same.generation>fresh.generation && same.lines.count==1 && same.lines[0].contains("REWRITTEN"),"IN_PLACE_REWRITE_DETECTED")
    let idle=try await reader.readBatch()
    check(idle.generation==same.generation && idle.lines.isEmpty,"GROWING_LOG_NOT_REPLAYED")
    try fm.removeItem(at:tmp);print("ASSET_LOG_ROTATION_TESTS=PASS");exit(0)
 } catch {print("ASSET_LOG_ROTATION_TESTS=FAIL");try? fm.removeItem(at:tmp);exit(1)}
}
RunLoop.main.run()
