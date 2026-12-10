import Foundation
import Darwin
func check(_ value:Bool,_ name:String) {if !value {print(name+"=FAIL");exit(1)};print(name+"=PASS")}
var observedProgress:[(Int64,Int64)]=[]
let payload=Data([0x50,0x4b,3,4,1,2,3,4])
final class MockProtocol:URLProtocol {
    static var mode="ok"
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest {request}
    override func startLoading() {
        let mode=Self.mode
        if mode == "hang" {return}
        let headers=mode == "unknown" ? [:] : ["Content-Length":mode == "oversized" ? "1000" : "8"]
        let response=HTTPURLResponse(url:request.url!,statusCode:mode == "http" ? 403 : 200,httpVersion:"HTTP/1.1",headerFields:headers)!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:payload)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
func fetch(_ mode:String,maximum:Int64=100)->Result<TemporaryIPA,Error> {
    observedProgress=[]
    MockProtocol.mode=mode
    let config=URLSessionConfiguration.ephemeral;config.protocolClasses=[MockProtocol.self]
    var result:Result<TemporaryIPA,Error>?
    let transfer=IPATransfer(maximum:maximum,configuration:config,progress:{observedProgress.append(($0,$1))}) {result=$0}
    transfer.start(URL(string:"https://example.test/archive.ipa")!)
    if mode == "hang" {
        transfer.setPaused(true)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.05){transfer.cancel()}
    }
    let deadline=Date().addingTimeInterval(8)
    while result == nil && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.01))}
    check(result != nil,"CALLBACK_"+mode)
    withExtendedLifetime(transfer) {}
    return result!
}
let valid=Data(#"[{"name":"Fortnite-44.00_Tweaked_fixed.ipa","download_url":"https://example.test/game.ipa","description":"Tweaked IPA\nKBM support"}]"#.utf8)
let entries=try IPAEntry.decode(valid)
check(entries[0].displayName == "Fortnite 44.00 Tweaked fixed","DISPLAY_NAME_NORMALIZATION")
check(entries[0].description.contains("KBM support"),"CATALOG_DESCRIPTION_PRESERVED")
let versionNames=["Fortnite-44.00.ipa","Fortnite-44.00.1_KBM.ipa","Fortnite-44.00.10_Tweaked.ipa","Fortnite-44.00.2.ipa"]
let versionEntries=versionNames.map{IPAEntry(name:$0,downloadURL:URL(string:"https://example.test/game.ipa")!,description:"")}
check(versionEntries[1].gameVersion=="44.00.1","HOTFIX_VERSION_NOT_TRUNCATED")
check(IPAEntry.latestVersion(in:versionEntries)=="44.00.10","LATEST_HOTFIX_SORTS_NUMERICALLY")
check(IPAEntry.latestVersion(in:[])=="—","EMPTY_CATALOG_VERSION_FALLBACK")
for bad in ["[]",String(decoding:valid,as:UTF8.self).replacingOccurrences(of:"https:",with:"http:"),String(decoding:valid,as:UTF8.self).replacingOccurrences(of:"Fortnite-44.00_Tweaked_fixed.ipa",with:"../game.ipa")] {
 do {_=try IPAEntry.decode(Data(bad.utf8));check(false,"INVALID_CATALOG_REJECTED")}catch {print("INVALID_CATALOG_REJECTED=PASS")}
}
check(!IPAEntry.secure(URL(string:"https://user:pass@example.test/a")!),"URL_CREDENTIALS_REJECTED")
let baseline=Set(try FileManager.default.contentsOfDirectory(atPath:FileManager.default.temporaryDirectory.path).filter{$0.hasPrefix("FnMacDownload-")})
for mode in ["ok","unknown"] {
 let file=try fetch(mode).get()
 check(try Data(contentsOf:file.file) == payload,"STREAMED_BYTES_"+mode)
 check(observedProgress.last?.0==Int64(payload.count),"FINAL_PROGRESS_BYTES_"+mode)
 check(observedProgress.last?.1 == (mode == "unknown" ? -1 : Int64(payload.count)),"FINAL_PROGRESS_TOTAL_"+mode)
 check(zip(observedProgress,observedProgress.dropFirst()).allSatisfy{$0.0.0 <= $0.1.0},"PROGRESS_MONOTONIC_"+mode)
 let permissions=try FileManager.default.attributesOfItem(atPath:file.directory.path)[.posixPermissions] as! NSNumber
 check(permissions.intValue & 0o777 == 0o700,"PRIVATE_DIRECTORY_"+mode)
 let path=file.directory.path;file.cleanup()
 check(!FileManager.default.fileExists(atPath:path),"SUCCESS_CLEANUP_"+mode)
}
for mode in ["http","oversized","hang"] {
 if case .success = fetch(mode) {check(false,"FAILURE_EXPECTED_"+mode)}
 print("REJECT_OR_CANCEL_"+mode+"=PASS")
}
if case .success = fetch("ok",maximum:4) {check(false,"STREAM_LIMIT")}
let after=Set(try FileManager.default.contentsOfDirectory(atPath:FileManager.default.temporaryDirectory.path).filter{$0.hasPrefix("FnMacDownload-")})
check(after==baseline,"NO_TEMPORARY_DOWNLOAD_LEAKS")
print("IPA_DOWNLOAD_TESTS=PASS")
