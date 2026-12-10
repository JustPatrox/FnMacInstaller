import Foundation
import AppKit
import Darwin
import UniformTypeIdentifiers

// Request format and DirectFile layout adapted from FnMacAssistant's
// UpdateAssistantManager (Isacucho / Altermine); full license in ThirdPartyNotices.
// No URL, account data, or raw game-log text is published in the UI.
struct AssetRequest: Equatable {
    let url:URL, relative:String, size:Int64, target:String, part:Int, parts:Int
}
enum AssetPlan {
    static let request = try! NSRegularExpression(pattern:#"InstallBundleSourceBPS: Requesting Chunk \S* from CDN for Request (\S+) \[(\d+)/(\d+)\]: (\d+) (https://\S+) \[(ChunkDb|Direct Install)\]$"#)
    static func allowedURL(_ u:URL)->Bool {
        guard IPAEntry.secure(u),u.port==nil || u.port==443,let h=u.host?.lowercased() else{return false}
        return h=="download.epicgames.com" || h=="epicgames-download1.akamaized.net" ||
            h=="epicgames-download2.akamaized.net" || h=="epicgames-download3.akamaized.net"
    }
    static func components(_ path:String)throws->[String] {
        let path=path.replacingOccurrences(of:"\\",with:"/")
        let parts=path.components(separatedBy:"/")
        guard !path.isEmpty,path.utf8.count<=2048,parts.count<=32,
              parts.allSatisfy({!$0.isEmpty && $0 != "." && $0 != ".." && !$0.hasPrefix(".") &&
                  !$0.contains(":") && !$0.contains("%") && !$0.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains)}) else {
            throw DownloadError("The game requested an invalid resource path.")
        }
        return parts
    }
    static func directFile(_ text:String,path:String)->(String,Int64)? {
        for line in text.split(whereSeparator:\.isNewline) {
            guard let a=line.range(of:"DirectFile=\""),let b=line[a.upperBound...].firstIndex(of:"\"") else{continue}
            let p=line[a.upperBound..<b].split(separator:",",omittingEmptySubsequences:false)
            guard p.count>=4, String(p[0]).trimmingCharacters(in:CharacterSet(charactersIn:"/"))==path.trimmingCharacters(in:CharacterSet(charactersIn:"/")) else{continue}
            guard let size=Int64(p[3]) ?? Int64(p[2]),size>0 else{return nil}
            return (String(p[1]),size)
        }
        return nil
    }
    static func parse(_ line:String,config:String?)throws->AssetRequest? {
        guard line.utf8.count<=16384,line.contains("LogFortInstallBundleManager:") else{return nil}
        guard let m=request.firstMatch(in:line,range:NSRange(line.startIndex...,in:line)) else{return nil}
        func value(_ i:Int)->String {String(line[Range(m.range(at:i),in:line)!])}
        let target=value(1)
        guard let part=Int(value(2)),let parts=Int(value(3)),parts>0,parts<=10000,part>=0,part<=parts,
              let reported=Int64(value(4)),reported>0,let url=URL(string:value(5)),allowedURL(url) else {
            throw DownloadError("The game requested an invalid download or an unrecognized CDN.")
        }
        var name=url.lastPathComponent, size=reported
        if value(6)=="Direct Install" {
            guard let config,let entry=directFile(config,path:url.path) else {
                throw DownloadError("A Direct Install request has no matching Full.ini entry. No game files were changed.")
            }
            name=entry.0;size=entry.1
        }
        guard size>0,size<=16*1024*1024*1024 else{throw DownloadError("A requested resource exceeds the supported size.")}
        let rel=(try components("PersistentDownloadDir/ChunkDownload/"+target+"/"+name)).joined(separator:"/")
        return AssetRequest(url:url,relative:rel,size:size,target:target,part:part,parts:parts)
    }
    // Default-tag naming used by FnMacAssistant. Resolve against this selected
    // installation's bundled tags, never the hard-coded Wrapper application.
    static func placeholder(_ r:AssetRequest,tags:URL)->(AssetRequest,URL?) {
        let path=r.relative.lowercased()
        guard path.contains("/defaulttags/"),(path as NSString).lastPathComponent.hasPrefix("tagplaceholder"),
              path.hasSuffix(".txt") else{return (r,nil)}
        let target=r.target.lowercased()
        var candidates=[String]()
        if let re=try? NSRegularExpression(pattern:#"^lang\.([a-z]{2}(?:-[a-z0-9]{2,3})?)(optional)?$"#),
           let m=re.firstMatch(in:target,range:NSRange(target.startIndex...,in:target)),
           let range=Range(m.range(at:1),in:target) {
            let code=String(target[range]),optional=m.range(at:2).location != NSNotFound
            candidates=optional ? ["tagplaceholder_lang"+code+"optional.txt","tagplaceholder_lang"+code+".txt"] :
                ["tagplaceholder_lang"+code+".txt","tagplaceholder_lang"+code+"optional.txt"]
        } else {
            let optional=target.contains("optional")
            var normalized=target.replacingOccurrences(of:"optional",with:"")
            for c in ["."," ","-"] {normalized=normalized.replacingOccurrences(of:c,with:"_")}
            while normalized.contains("__"){normalized=normalized.replacingOccurrences(of:"__",with:"_")}
            normalized=normalized.trimmingCharacters(in:CharacterSet(charactersIn:"_"))
            if normalized.hasPrefix("gfp"),!normalized.hasPrefix("gfp_"),normalized.count>3 {normalized="gfp_"+normalized.dropFirst(3)}
            if normalized=="gfp_brcosmeticsinstallondemand" {normalized="gfp_brcosmeticsondemandiad"}
            candidates=optional ? ["tagplaceholder_"+normalized+"optional.txt","tagplaceholder_"+normalized+".txt"] :
                ["tagplaceholder_"+normalized+".txt","tagplaceholder_"+normalized+"optional.txt"]
        }
        let names=(try? FileManager.default.contentsOfDirectory(atPath:tags.path)) ?? []
        let match=candidates.compactMap{candidate in names.first{$0.lowercased()==candidate}}.first
        let filename=match ?? candidates.first ?? (r.relative as NSString).lastPathComponent
        let relative=((r.relative as NSString).deletingLastPathComponent as NSString).appendingPathComponent(filename)
        let value=AssetRequest(url:r.url,relative:relative,size:r.size,target:r.target,part:r.part,parts:r.parts)
        return (value,match.map{tags.appendingPathComponent($0)})
    }
    static func gameRoot(_ folder:URL)throws->URL {
        let u=folder.standardizedFileURL
        guard u.lastPathComponent=="FortniteGame",
              u.deletingLastPathComponent().lastPathComponent=="Documents",
              u.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent=="Data" else {
            throw DownloadError("Choose Data/Documents/FortniteGame inside Fortnite’s container.")
        }
        for item in [u,u.deletingLastPathComponent(),u.deletingLastPathComponent().deletingLastPathComponent()] {
            var st=stat()
            guard lstat(item.path,&st)==0,(st.st_mode&S_IFMT)==S_IFDIR,st.st_uid==getuid() else {
                throw DownloadError("The selected game-data directory is missing, linked, or belongs to another user.")
            }
        }
        return u
    }
    struct Detection {
        var verified:[URL]=[]
        var candidates:[URL]=[]
    }
    private static func adapterMarker(_ root:URL)->Bool {
        let u=root.deletingLastPathComponent().appendingPathComponent("FnMacDisplay.log")
        let fd=Darwin.open(u.path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK)
        guard fd>=0 else{return false}
        let f=FileHandle(fileDescriptor:fd,closeOnDealloc:true);defer{try? f.close()}
        var st=stat()
        guard fstat(fd,&st)==0,(st.st_mode&S_IFMT)==S_IFREG,st.st_uid==getuid(),
              st.st_size>0,let data=try? f.read(upToCount:65536),
              let text=String(data:data,encoding:.utf8) else{return false}
        return text.split(whereSeparator: \.isNewline).contains {
            $0.hasPrefix("titlebar=on style=") || $0.hasPrefix("titlebar=off style=") ||
                $0.hasPrefix("resize refreshed: view ") ||
                $0.hasPrefix("resize: view ") || $0.hasPrefix("resize queued: view ") ||
                $0.hasPrefix("resize settled: view ")
        }
    }
    static func detection(containers:URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers"))->Detection {
        let fm=FileManager.default
        var confirmed=Set<URL>(),all=Set<URL>()
        for c in (try? fm.contentsOfDirectory(at:containers,includingPropertiesForKeys:nil,options:[.skipsHiddenFiles])) ?? [] {
            let named=c.lastPathComponent=="com.epicgames.FortniteGame"
            guard named || UUID(uuidString:c.lastPathComponent) != nil,
                  let info=try? c.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]),
                  info.isDirectory==true,info.isSymbolicLink != true,
                  let root=try? gameRoot(c.appendingPathComponent("Data/Documents/FortniteGame")) else{continue}
            all.insert(root)
            // Own adapter log is sufficient to identify a managed data folder;
            // don't require privileged container-manager metadata for this case.
            if named || adapterMarker(root) {confirmed.insert(root);continue}
            let meta=c.appendingPathComponent(".com.apple.containermanagerd.metadata.plist")
            let fd=Darwin.open(meta.path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK)
            guard fd>=0 else{continue}
            let file=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
            defer{try? file.close()}
            var st=stat()
            guard fstat(fd,&st)==0,(st.st_mode&S_IFMT)==S_IFREG,
                  st.st_size>0,st.st_size<=1048576,
                  let data=try? file.read(upToCount:1048576),
                  let p=try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
                  p["MCMMetadataIdentifier"] as? String=="com.epicgames.FortniteGame" else{continue}
            confirmed.insert(root)
        }
        return Detection(verified:confirmed.sorted{$0.path<$1.path},candidates:all.sorted{$0.path<$1.path})
    }
    static func locate(containers:URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers"))->[URL] {
        detection(containers:containers).verified
    }
    static func folderTitle(_ u:URL,verified:Bool,index:Int)->String {
        var st=stat()
        let log=u.appendingPathComponent("Saved/Logs/FortniteGame.log")
        let name=verified ? "FnMacInstaller game data" : "Other Fortnite game data"
        if lstat(log.path,&st)==0,(st.st_mode&S_IFMT)==S_IFREG {
            let date=Date(timeIntervalSince1970:Double(st.st_mtimespec.tv_sec))
            let fmt=DateFormatter();fmt.dateStyle = .short;fmt.timeStyle = .short
            return "\(name) — last played \(fmt.string(from:date)) (\(index+1))"
        }
        return "\(name) (\(index+1))"
    }
    static func child(_ relative:String,in root:URL,create:Bool)throws->URL {
        _=try gameRoot(root)
        let parts=try components(relative);let fm=FileManager.default
        var u=root
        for (i,p) in parts.enumerated() {
            u.appendPathComponent(p)
            var st=stat()
            if lstat(u.path,&st)==0 {
                guard st.st_uid==getuid(),i==parts.count-1 ? (st.st_mode&S_IFMT)==S_IFREG : (st.st_mode&S_IFMT)==S_IFDIR else {
                    throw DownloadError("A resource destination is linked or is not a regular file/directory.")
                }
            } else if errno==ENOENT {
                if create && i<parts.count-1 {try fm.createDirectory(at:u,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])}
            } else {throw DownloadError("A resource destination is inaccessible.")}
        }
        return u
    }
    // Compare a destination's state just before each replacement. Preserve previous
    // bytes in a private backup until the whole batch commits; recover on any error.
    static func apply(_ items:[(AssetRequest,URL)],root:URL,isClosed:()->Bool,
                      fault:(()->Void)?=nil)throws {
        guard isClosed() else{throw DownloadError("Close Fortnite before applying resources.")}
        _=try gameRoot(root)
        guard Set(items.map{$0.0.relative.lowercased()}).count==items.count else{throw DownloadError("Conflicting resource destinations. No files were changed.")}
        let fm=FileManager.default
        let stage=root.appendingPathComponent(".FnMacAssetBatch-"+UUID().uuidString)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var committed=[(URL,URL?,Data?)]()
        var preserve=false
        defer{if !preserve {try? fm.removeItem(at:stage)}}
        do {
            for (n,item) in items.enumerated() {
                guard isClosed() else{throw DownloadError("Fortnite reopened. Apply stopped.")}
                let (entry,source)=item,dest=try child(entry.relative,in:root,create:true)
                guard let sz=(try fm.attributesOfItem(atPath:source.path)[.size]) as? NSNumber,sz.int64Value==entry.size else{throw DownloadError("Downloaded resource size does not match.")}
                var before=stat()
                let existed=lstat(dest.path,&before)==0
                let candidate=stage.appendingPathComponent("new-\(n)"),backup=stage.appendingPathComponent("old-\(n)")
                try fm.copyItem(at:source,to:candidate)
                fault?()
                let checked=try child(entry.relative,in:root,create:false);var now=stat()
                let present=lstat(checked.path,&now)==0
                guard isClosed(),present==existed, !existed || (before.st_ino==now.st_ino && before.st_dev==now.st_dev &&
                    before.st_size==now.st_size && before.st_mtimespec.tv_sec==now.st_mtimespec.tv_sec &&
                    before.st_mtimespec.tv_nsec==now.st_mtimespec.tv_nsec) else{throw DownloadError("A destination changed during download. Restart Update Assets.")}
                if existed {try fm.moveItem(at:dest,to:backup)}
                do {try fm.moveItem(at:candidate,to:dest)} catch {
                    if existed {try? fm.moveItem(at:backup,to:dest)};throw error
                }
                let identity=try? PropertyListSerialization.data(fromPropertyList:["inode":NSNumber(value:inode(dest))],format:.binary,options:0)
                committed.append((dest,existed ? backup:nil,identity))
            }
        } catch {
            for (dest,backup,identity) in committed.reversed() {
                let own=try? PropertyListSerialization.data(fromPropertyList:["inode":NSNumber(value:inode(dest))],format:.binary,options:0)
                guard own==identity else{preserve=true;continue}
                do {try fm.removeItem(at:dest);if let backup{try fm.moveItem(at:backup,to:dest)}} catch {preserve=true}
            }
            if preserve {throw DownloadError("Some files changed during recovery. Original backups remain in the game-data folder; do not delete .FnMacAssetBatch folders.")}
            throw error
        }
    }
    private static func inode(_ u:URL)->UInt64 {var s=stat();return lstat(u.path,&s)==0 ? UInt64(s.st_ino):0}
}

struct AssetLogBatch:Sendable {
    let lines:[String]
    let generation:UInt64
}
actor AssetLogReader {
    let url:URL
    private var offset:UInt64=0,identity:UInt64?
    private var partial=Data(),prefix=Data()
    private var generation:UInt64=0
    init(_ url:URL){self.url=url}
    func read()throws->[String] {try readBatch().lines}
    func readBatch()throws->AssetLogBatch {
        let fd=Darwin.open(url.path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK)
        if fd<0 {
            if errno==ENOENT {
                if identity != nil {
                    identity=nil;offset=0;partial.removeAll();prefix.removeAll();generation &+= 1
                }
                return AssetLogBatch(lines:[],generation:generation)
            }
            throw DownloadError("The game log cannot be opened.")
        }
        let f=FileHandle(fileDescriptor:fd,closeOnDealloc:true);defer{try? f.close()}
        var s=stat();guard fstat(fd,&s)==0,(s.st_mode&S_IFMT)==S_IFREG,s.st_uid==getuid(),s.st_size>=0 else{throw DownloadError("Invalid game log.")}
        let head=try f.read(upToCount:128) ?? Data()
        let replaced=identity.map{$0 != UInt64(s.st_ino)} ?? false
        let truncated=UInt64(s.st_size)<offset
        let rewritten = !prefix.isEmpty && !head.starts(with:prefix)
        if replaced || truncated || rewritten {
            // Opening Fortnite may rotate or truncate its previous log. The reader
            // follows the new file; the caller must discard its old batch/config.
            offset=0;partial.removeAll();generation &+= 1
        }
        prefix=head
        identity=UInt64(s.st_ino)
        try f.seek(toOffset:offset)
        var output=[String]()
        for _ in 0..<16 {
            let bytes=try f.read(upToCount:262144) ?? Data();if bytes.isEmpty{break}
            offset+=UInt64(bytes.count);partial.append(bytes)
            let lines=partial.split(separator:10,omittingEmptySubsequences:false)
            for l in lines.dropLast() where l.count<=16384 {
                if let text=String(data:l,encoding:.utf8),
                   text.contains("InstallBundleSourceBPS:"){output.append(text)}
            }
            partial=lines.last.map{Data($0)} ?? Data()
            if partial.count>16384{partial.removeAll()}
        }
        return AssetLogBatch(lines:output,generation:generation)
    }
}

private final class AssetActivityFlag:@unchecked Sendable {
    private let lock=NSLock()
    private var value=false
    func get()->Bool {lock.lock();defer{lock.unlock()};return value}
    func set(_ active:Bool){lock.lock();value=active;lock.unlock()}
}
@MainActor final class AssetUpdateAssistant:ObservableObject {
    private let activity=AssetActivityFlag()
    nonisolated var blocksInstallation:Bool {activity.get()}
    @Published var app=URL(fileURLWithPath:"/Applications/Fortnite.app")
    @Published var root:URL?
    @Published var running=false {didSet{activity.set(running)}}
    @Published var paused=false
    @Published var done=false
    @Published var showConsole=false
    @Published var status="Ready"
    @Published var log=""
    @Published var downloaded:Int64=0
    @Published var total:Int64=0
    private var operation:Task<Void,Never>?,transfer:IPATransfer?
    var installationBusy:()->Bool={false}
    private func note(_ text:String){log=String((log+text+"\n").suffix(16000))}
    private let folderStore:UserDefaults
    private let folderKey="AssetsGameDataBookmark"
    init(store:UserDefaults = UserDefaults(suiteName:"local.fnmacinstaller.options") ?? .standard) {
        folderStore=store
        if let bytes=folderStore.data(forKey:folderKey) {
            var stale=false
            if let u=try? URL(resolvingBookmarkData:bytes,options:[.withoutUI],relativeTo:nil,bookmarkDataIsStale:&stale),
               let valid=try? AssetPlan.gameRoot(u) {root=valid;status="Using your selected game-data folder."}
        }
    }
    private func remember(_ u:URL) {
        root=u
        if let bytes=try? u.bookmarkData(options:[],includingResourceValuesForKeys:nil,relativeTo:nil) {
            folderStore.set(bytes,forKey:folderKey)
        }
        status="Game data found."
    }
    func detect(prompt:Bool=true) {
        guard !running else{return}
        let report=AssetPlan.detection()
        if report.verified.count==1 {remember(report.verified[0]);return}
        let choices=report.verified.isEmpty ? report.candidates:report.verified
        root=nil
        guard !choices.isEmpty else{
            status="No accessible Fortnite data folder found. Choose folder… can grant access to Data/Documents/FortniteGame."
            if prompt {chooseData()}
            return
        }
        status="Found \(choices.count) game-data folder(s). Click Detect to choose the correct installation."
        guard prompt else{return}
        let alert=NSAlert()
        alert.messageText="Choose Fortnite’s game data"
        alert.informativeText="Several installations or unavailable metadata can make automatic selection ambiguous. The matching FnMacInstaller folder is selected automatically when it can be identified. If the entries are unrecognized, cancel, open your installed Fortnite once, then Detect again. No files will be changed."
        let picker=NSPopUpButton(frame:NSRect(x:0,y:0,width:540,height:28))
        for (index,u) in choices.enumerated() {
            picker.addItem(withTitle:AssetPlan.folderTitle(u,verified:report.verified.contains(u),index:index))
            picker.lastItem?.toolTip=u.path
        }
        alert.accessoryView=picker
        alert.addButton(withTitle:"Use Selected Folder");alert.addButton(withTitle:"Cancel")
        if alert.runModal() == .alertFirstButtonReturn,choices.indices.contains(picker.indexOfSelectedItem) {
            do {remember(try AssetPlan.gameRoot(choices[picker.indexOfSelectedItem]))}catch{status=error.localizedDescription}
        }
    }
    func chooseApp() {
        guard !running else{return}
        let p=NSOpenPanel();p.canChooseDirectories=false;p.allowedContentTypes=[.applicationBundle];p.directoryURL=app.deletingLastPathComponent()
        if p.runModal() == .OK,let u=p.url{app=u}
    }
    func chooseData() {
        guard !running else{return}
        let p=NSOpenPanel();p.title="Choose Data/Documents/FortniteGame";p.canChooseDirectories=true;p.canChooseFiles=false
        p.directoryURL=root?.deletingLastPathComponent() ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers")
        if p.runModal() == .OK,let u=p.url {
            do{remember(try AssetPlan.gameRoot(u))}catch{status=error.localizedDescription}
        }
    }
    private func games()->[NSRunningApplication] {
        let p=app.standardizedFileURL.path
        return NSWorkspace.shared.runningApplications.filter {a in
            guard let u=a.bundleURL?.standardizedFileURL.path else{return false}
            return u==p || u.hasPrefix(p+"/")
        }
    }
    func start() {
        guard !running,!installationBusy() else{status="Finish the installation or profile change first.";return}
        guard let root else{detect();return}
        guard FileManager.default.fileExists(atPath:app.appendingPathComponent("Contents/Resources/Fortnite.app/Info.plist").path) else{status="Choose the outer Fortnite.app installed by FnMacInstaller.";return}
        running=true;done=false;paused=false;downloaded=0;total=0;log=""
        operation=Task {do{try await run(root)}catch{
            status=Task.isCancelled ? "Stopped. Previously installed resources were preserved." : error.localizedDescription
            note(status)
        };transfer=nil;running=false;paused=false}
    }
    func stop(){operation?.cancel();transfer?.cancel()}
    func togglePause(){guard let transfer else{return};paused.toggle();transfer.setPaused(paused)}
    func openGame(){guard !running else{return};NSWorkspace.shared.open(app)}
    private func download(_ entry:AssetRequest,base:Int64)async throws->TemporaryIPA {
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { continuation in
            let t=IPATransfer(maximum:entry.size,validateURL:AssetPlan.allowedURL,progress:{[weak self] n,_ in
                self?.downloaded=base+n
            },completion:{result in continuation.resume(with:result)})
            transfer=t
            t.start(entry.url)
        }
    }
    private func run(_ selected:URL)async throws {
        let root=try AssetPlan.gameRoot(selected)
        if games().isEmpty {
            status="Launching Fortnite…";NSWorkspace.shared.open(app)
            for _ in 0..<60 {try Task.checkCancellation();if !games().isEmpty{break};try await Task.sleep(nanoseconds:500_000_000)}
        }
        guard !games().isEmpty else{throw DownloadError("Fortnite did not start. Open it, then start Update Assets again.")}
        let started=games().compactMap(\.launchDate).min() ?? Date()
        let date=DateFormatter();date.locale=Locale(identifier:"en_US_POSIX");date.timeZone=TimeZone(secondsFromGMT:0);date.dateFormat="yyyy.MM.dd-HH.mm.ss:SSS"
        let reader=AssetLogReader(root.appendingPathComponent("Saved/Logs/FortniteGame.log"))
        var config:String?,requests=[String:AssetRequest](),parts=[String:Set<Int>](),expected=[String:Int]()
        var last=Date(),seen=false
        var generation:UInt64=0
        status="Waiting for download requests…"
        note("For a game mode, select it in Fortnite and click Download. Only this installation will be closed when a complete request batch is detected.")
        while true {
            try Task.checkCancellation()
            let batch=try await reader.readBatch()
            if batch.generation != generation {
                generation=batch.generation
                config=nil;requests.removeAll();parts.removeAll();expected.removeAll()
                last=Date();seen=false
                note("Fortnite refreshed its log. Following the new log and discarding older requests.")
            }
            for line in batch.lines {
                guard line.count>=25,let stamp=date.date(from:String(line.dropFirst().prefix(23))),stamp>=started.addingTimeInterval(-2) else{continue}
                if line.contains("download config file"),let range=line.range(of:"FortniteGame/"),line.hasSuffix("Full.ini") {
                    let rel=String(line[range.upperBound...]).trimmingCharacters(in:.whitespacesAndNewlines)
                    let url=try AssetPlan.child(rel,in:root,create:false)
                    let f=try FileHandle(forReadingFrom:url);defer{try? f.close()}
                    let bytes=try f.read(upToCount:16*1024*1024+1) ?? Data()
                    guard bytes.count<=16*1024*1024,let text=String(data:bytes,encoding:.utf8) else{throw DownloadError("Download configuration is invalid.")}
                    config=text
                }
                if let r=try AssetPlan.parse(line,config:config) {
                    if let old=requests[r.relative],(old.url != r.url || old.size != r.size || old.target != r.target) {throw DownloadError("Conflicting download requests. Restart Fortnite and try again.")}
                    requests[r.relative]=r;parts[r.target,default:[]].insert(r.part);expected[r.target]=max(expected[r.target] ?? 0,r.parts)
                    guard requests.count<=10000 else{throw DownloadError("Too many download requests.")}
                    last=Date();seen=true
                }
            }
            if seen && Date().timeIntervalSince(last)>=3 {
                let complete=expected.allSatisfy{parts[$0.key]?.count==$0.value}
                if complete{break}
                if Date().timeIntervalSince(last)>15{throw DownloadError("The log has an incomplete chunk list. No resource files were changed; restart Fortnite and try again.")}
            }
            if !seen && Date().timeIntervalSince(last)>180{throw DownloadError("No chunk requests detected. This error may be a connection issue, not a missing resource download.")}
            status=seen ? "Collecting chunk requests (\(requests.count))…" : "Waiting for download requests…"
            try await Task.sleep(nanoseconds:500_000_000)
        }
        status="Closing Fortnite before downloading…"
        for g in games(){g.terminate()}
        for _ in 0..<40 {try Task.checkCancellation();if games().isEmpty{break};try await Task.sleep(nanoseconds:250_000_000)}
        guard games().isEmpty else{throw DownloadError("Fortnite is still running. Close it and start Update Assets again.")}
        let entries=requests.values.sorted{$0.relative<$1.relative}
        total=entries.reduce(0){$0+$1.size}
        guard total<=512*1024*1024*1024 else{throw DownloadError("The requested batch is too large.")}
        let space=try root.resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage ?? 0
        guard space>total*2+256*1024*1024 else{throw DownloadError("Not enough free space to stage and apply this resource batch.")}
        var staged=[(AssetRequest,URL)](),owners=[TemporaryIPA]()
        defer{owners.forEach{$0.cleanup()}}
        var base:Int64=0
        for (i,e) in entries.enumerated() {
            try Task.checkCancellation()
            status="Downloading resource \(i+1) of \(entries.count)…"
            let owned=try await download(e,base:base);owners.append(owned)
            guard (try FileManager.default.attributesOfItem(atPath:owned.file.path)[.size] as? NSNumber)?.int64Value==e.size else{throw DownloadError("A downloaded resource was incomplete. No batch was applied.")}
            let tags=app.appendingPathComponent("Contents/Resources/Fortnite.app/cookeddata/fortnitegame/content/defaulttags")
            let (renamed,placeholder)=AssetPlan.placeholder(e,tags:tags)
            var applying=renamed
            if let placeholder {
                let properties=try placeholder.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                guard properties.isRegularFile==true,properties.isSymbolicLink != true,
                      (properties.fileSize ?? Int.max)<=1024*1024 else {throw DownloadError("Invalid bundled default tag.")}
                let bytes=try Data(contentsOf:placeholder)
                try bytes.write(to:owned.file,options:.atomic)
                applying=AssetRequest(url:e.url,relative:renamed.relative,size:Int64(bytes.count),target:e.target,part:e.part,parts:e.parts)
            }
            staged.append((applying,owned.file));base+=e.size;downloaded=base
            note("Resource \(i+1)/\(entries.count) downloaded and size checked.")
        }
        try Task.checkCancellation()
        status="Applying resource batch…"
        // Short filesystem transaction on a utility worker. Recheck running state at
        // every replacement; don't stop nsurlsessiond or touch unrelated containers.
        let selectedApp=app.standardizedFileURL.path
        try await Task.detached(priority:.utility) {
            try AssetPlan.apply(staged,root:root,isClosed:{
                !NSWorkspace.shared.runningApplications.contains{a in
                    guard let p=a.bundleURL?.standardizedFileURL.path else{return false}
                    return p==selectedApp || p.hasPrefix(selectedApp+"/")
                }
            })
        }.value
        status="Batch ready. Open Fortnite and click Download to let the game verify and finish installation."
        note(status);done=true
    }
}
