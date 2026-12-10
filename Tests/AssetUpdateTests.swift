import Foundation
import AppKit
import Darwin
func check(_ x:Bool,_ n:String){print(n+"="+(x ? "PASS":"FAIL"));if !x{exit(1)}}
func rejects(_ n:String,_ f:()throws->Void){do{try f();check(false,n)}catch{check(true,n)}}
let fm=FileManager.default
let tmp=fm.temporaryDirectory.appendingPathComponent("AssetFixture-"+UUID().uuidString)
try fm.createDirectory(at:tmp,withIntermediateDirectories:false)
defer{try? fm.removeItem(at:tmp)}
let containers=tmp.appendingPathComponent("Library/Containers")
let container=containers.appendingPathComponent("com.epicgames.FortniteGame")
let root=container.appendingPathComponent("Data/Documents/FortniteGame")
try fm.createDirectory(at:root,withIntermediateDirectories:true)
check(AssetPlan.locate(containers:containers).map(\.path)==[root.path],"NAMED_CONTAINER")
let uuid=containers.appendingPathComponent(UUID().uuidString)
let second=uuid.appendingPathComponent("Data/Documents/FortniteGame")
try fm.createDirectory(at:second,withIntermediateDirectories:true)
try PropertyListSerialization.data(fromPropertyList:["MCMMetadataIdentifier":"com.epicgames.FortniteGame"],format:.binary,options:0).write(to:uuid.appendingPathComponent(".com.apple.containermanagerd.metadata.plist"))
check(AssetPlan.locate(containers:containers).count==2,"UUID_CONTAINER_AND_AMBIGUITY")
let opaque=containers.appendingPathComponent(UUID().uuidString)
let publicRoot=opaque.appendingPathComponent("Data/Documents/FortniteGame")
try fm.createDirectory(at:publicRoot,withIntermediateDirectories:true)
let publicMarker=publicRoot.deletingLastPathComponent().appendingPathComponent("FnMacDisplay.log")
try Data("titlebar=on style=32783 closeHidden=0 miniHidden=0 zoomHidden=0\n".utf8).write(to:publicMarker)
check(AssetPlan.locate(containers:containers).count==3,"PUBLIC_MARKER_WITHOUT_METADATA")
// Older installed games wrote different diagnostic prefixes; do not ask users
// to distinguish UUIDs just because the public marker predates current builds.
for prefix in ["resize: view ","resize queued: view ","resize settled: view "] {
    try Data((prefix+"1664x1040\n").utf8).write(to:publicMarker)
    check(AssetPlan.locate(containers:containers).count==3,"HISTORICAL_DISPLAY_MARKER")
}
let friendly=AssetPlan.folderTitle(publicRoot,verified:true,index:0)
check(friendly.contains("FnMacInstaller") && !friendly.contains(opaque.lastPathComponent),"CHOOSER_USES_HUMAN_LABELS")
let unidentified=containers.appendingPathComponent(UUID().uuidString+"/Data/Documents/FortniteGame")
try fm.createDirectory(at:unidentified,withIntermediateDirectories:true)
let report=AssetPlan.detection(containers:containers)
check(report.verified.count==3 && report.candidates.count==4,"UNVERIFIED_FOLDERS_REQUIRE_CHOICE")
try fm.removeItem(at:publicMarker);try fm.createSymbolicLink(at:publicMarker,withDestinationURL:tmp.appendingPathComponent("not-a-marker"))
check(AssetPlan.locate(containers:containers).count==2,"SYMLINK_MARKER_NOT_TRUSTED")
let suite="AssetSelection-"+UUID().uuidString
let store=UserDefaults(suiteName:suite)!
defer{store.removePersistentDomain(forName:suite)}
let bookmark=try root.bookmarkData(options:[],includingResourceValuesForKeys:nil,relativeTo:nil)
store.set(bookmark,forKey:"AssetsGameDataBookmark")
MainActor.assumeIsolated {
    let m=AssetUpdateAssistant(store:store)
    check(m.root?.resolvingSymlinksInPath().path==root.resolvingSymlinksInPath().path,"SELECTED_FOLDER_RESTORED")
}
store.removeObject(forKey:"AssetsGameDataBookmark")
func line(_ target:String="Core",_ filename:String="file.chunkdb",_ size:Int=3,_ kind:String="ChunkDb")->String {
    "LogFortInstallBundleManager: Display: InstallBundleSourceBPS: Requesting Chunk abc from CDN for Request \(target) [1/1]: \(size) https://download.epicgames.com/Cloud/\(filename) [\(kind)]"
}
let r=try AssetPlan.parse(line(),config:nil)!
check(r.relative=="PersistentDownloadDir/ChunkDownload/Core/file.chunkdb" && r.size==3,"CHUNKDB_MAPPING")
let conf="DirectFile=\"/Cloud/file.chunkdb,FortniteGame/Content/a.pak,notanumber,4\""
let direct=try AssetPlan.parse(line("Mode","file.chunkdb",3,"Direct Install"),config:conf)!
check(direct.relative.hasSuffix("Mode/FortniteGame/Content/a.pak") && direct.size==4,"DIRECT_CONFIG_MAPPING")
rejects("MISSING_DIRECT_CONFIG"){_ = try AssetPlan.parse(line("Mode","file.chunkdb",3,"Direct Install"),config:nil)}
rejects("TRAVERSAL_REJECTED"){_ = try AssetPlan.parse(line("../Escape"),config:nil)}
rejects("FOREIGN_CDN_REJECTED"){_ = try AssetPlan.parse(line().replacingOccurrences(of:"download.epicgames.com",with:"attacker.example"),config:nil)}
rejects("DIRECT_TRAVERSAL_REJECTED"){_ = try AssetPlan.parse(line("Mode","file.chunkdb",3,"Direct Install"),config:conf.replacingOccurrences(of:"FortniteGame/Content/a.pak",with:"../escape"))}
let content=tmp.appendingPathComponent("download");try Data("new".utf8).write(to:content)
let dest=try AssetPlan.child(r.relative,in:root,create:true);try Data("old".utf8).write(to:dest)
rejects("OPEN_GAME_NEVER_MODIFIED"){try AssetPlan.apply([(r,content)],root:root,isClosed:{false})}
check(try Data(contentsOf:dest)==Data("old".utf8),"OPEN_GAME_OLD_BYTES")
try AssetPlan.apply([(r,content)],root:root,isClosed:{true})
check(try Data(contentsOf:dest)==Data("new".utf8),"CLOSED_GAME_APPLIES")
let b=AssetRequest(url:r.url,relative:r.relative+"2",size:3,target:r.target,part:1,parts:1)
let dest2=try AssetPlan.child(b.relative,in:root,create:true);try Data("two".utf8).write(to:dest2)
try Data("old".utf8).write(to:dest)
var writes=0
rejects("MID_BATCH_ERROR_ROLLS_BACK"){
    try AssetPlan.apply([(r,content),(b,content)],root:root,isClosed:{true},fault:{
        writes+=1
        if writes==2 {try? Data("external".utf8).write(to:dest2)}
    })
}
check(try Data(contentsOf:dest)==Data("old".utf8),"FIRST_FILE_RESTORED")
check(try Data(contentsOf:dest2)==Data("external".utf8),"EXTERNAL_CHANGE_PRESERVED")
let link=root.appendingPathComponent("PersistentDownloadDir/ChunkDownload/Linked")
try fm.createSymbolicLink(at:link,withDestinationURL:tmp)
rejects("LINK_DESTINATION_REJECTED"){_ = try AssetPlan.child("PersistentDownloadDir/ChunkDownload/Linked/file",in:root,create:true)}
check(!fm.fileExists(atPath:tmp.appendingPathComponent("file").path),"NO_OUTSIDE_WRITE")
let tags=tmp.appendingPathComponent("tags");try fm.createDirectory(at:tags,withIntermediateDirectories:false)
let tag=tags.appendingPathComponent("TagPlaceholder_LangEnOptional.txt");try Data("tag".utf8).write(to:tag)
let placeholder=AssetRequest(url:r.url,relative:"PersistentDownloadDir/ChunkDownload/Lang.enoptional/FortniteGame/Content/DefaultTags/tagplaceholder.txt",size:3,target:"Lang.enoptional",part:1,parts:1)
let resolved=AssetPlan.placeholder(placeholder,tags:tags)
check(resolved.0.relative.hasSuffix("TagPlaceholder_LangEnOptional.txt") && resolved.1?.path==tag.path,"DYNAMIC_LANGUAGE_TAG_FROM_SELECTED_INSTALL")
rejects("DUPLICATE_DESTINATION_REJECTED"){try AssetPlan.apply([(r,content),(r,content)],root:root,isClosed:{true})}

// Offline URLSession integration: actual streaming API, no Epic requests.
final class AssetProtocol:URLProtocol {
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest {request}
    override func startLoading(){
        let body=Data("net".utf8)
        let reply=HTTPURLResponse(url:request.url!,statusCode:200,httpVersion:nil,headerFields:["Content-Length":"3"])!
        client?.urlProtocol(self,didReceive:reply,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:body);client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading(){}
}
let configuration=URLSessionConfiguration.ephemeral;configuration.protocolClasses=[AssetProtocol.self]
var received:Result<TemporaryIPA,Error>?
let stream=IPATransfer(maximum:3,configuration:configuration,validateURL:AssetPlan.allowedURL,progress:{_,_ in},completion:{received=$0})
stream.start(r.url)
let deadline=Date().addingTimeInterval(3)
while received==nil && Date()<deadline {RunLoop.main.run(until:Date().addingTimeInterval(0.01))}
guard let result=received else{fatalError("download completion")}
let owned=try result.get();defer{owned.cleanup()}
try AssetPlan.apply([(r,owned.file)],root:root,isClosed:{true})
check(try Data(contentsOf:dest)==Data("net".utf8),"LOG_REQUEST_STREAM_DOWNLOAD_AND_APPLY")
var accepted:URLRequest?
stream.urlSession(URLSession.shared,task:URLSession.shared.dataTask(with:r.url),
    willPerformHTTPRedirection:HTTPURLResponse(url:r.url,statusCode:302,httpVersion:nil,headerFields:nil)!,
    newRequest:URLRequest(url:URL(string:"https://unrelated.example/file")!),
    completionHandler:{accepted=$0})
check(accepted==nil,"REDIRECT_OUTSIDE_CDN_REJECTED")
print("ASSET_UPDATE_TESTS=PASS")
