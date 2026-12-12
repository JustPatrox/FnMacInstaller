import AppKit
import Foundation
import Darwin

// Public Fortnite RPC identity, verified against Discord's application API.
// This local IPC integration is not an Epic/Discord endorsement. No OAuth token is used.
enum FortnitePresence {
    static let applicationID = "432980957394370572"
    // Same current purple F as the installed app, published as a standard PNG.
    // Pin the public asset revision: no download or image conversion in the game process.
    static let artworkURL = "https://raw.githubusercontent.com/JustPatrox/FnMacInstaller/3cc923394d7d33fc627e838d95d4fe0fb4191bb1/Assets/FortniteRPC.png"
    enum Phase: String { case playing = "Playing", loading = "Loading", lobby = "In Lobby", queued = "In Queue", joining = "Joining a Match", match = "In a Match" }
    enum PassKind: String { case free, premium }
    struct Track: Equatable {
        let title: String
        let artist: String
        let cover: String?
        let seconds: Int?
        var caption: String {
            let label = title + " by " + artist
            if label.utf8.count <= 128 { return label }
            var result = ""
            for ch in label {
                if result.utf8.count + ch.utf8.count > 125 { break }
                result.append(ch)
            }
            return result + "…"
        }
    }
    struct Performance: Equatable {
        let track: Track
        let started: Date
    }
    struct Context: Equatable {
        var phase: Phase = .playing
        var modeName: String?
        var variantName: String?
        var squadCapacity: Int?
        var partySize: Int?
        var partyCapacity: Int?
        var pass: PassKind?
        var level: Int?
        var matchStarted: Date?
        var performance: Performance?
    }
    static func activity(phase: Phase, started: Date) -> [String: Any] {
        activity(context: Context(phase: phase), started: started)
    }
    static func activity(context: Context, started: Date) -> [String: Any] {
        if context.phase == .match, let performance = context.performance {
            let track = performance.track
            return ["type": 0, "details": "Playing Festival", "state": track.caption,
                    "timestamps": ["start": Int(performance.started.timeIntervalSince1970)],
                    "assets": ["large_image": track.cover ?? artworkURL, "large_text": track.caption],
                    "instance": false]
        }
        let title = context.modeName ?? context.variantName ?? "Fortnite"
        // Experience metadata is authoritative for the displayed mode. A
        // playlist name is only a fallback, never a second appended mode.
        let details = String(title.prefix(128))
        var assets = ["large_image": artworkURL, "large_text": title]
        if let pass = context.pass {
            assets["small_image"] = pass == .premium ? "battlepass" : "freepass"
            var text = pass == .premium ? "Battle Pass" : "Free Pass"
            if let level = context.level, (1...1000).contains(level) { text += " | Level \(level)" }
            assets["small_text"] = text
        }
        var result: [String: Any] = ["type": 0, "details": details, "state": context.phase.rawValue,
             "timestamps": ["start": Int((context.phase == .match ? context.matchStarted ?? started : started).timeIntervalSince1970)],
             "assets": assets, "instance": false]
        if let size = context.partySize, let capacity = context.partyCapacity,
           (1...16).contains(size), (size...16).contains(capacity) {
            result["party"] = ["size": [size, capacity]]
        }
        return result
    }
    static func gameVersion(_ game: URL) -> String? {
        guard let data = try? Data(contentsOf: game.appendingPathComponent("Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return info["CFBundleShortVersionString"] as? String
    }
    static func confirmedPass(game: URL, defaults: UserDefaults = .standard) -> PassKind? {
        guard let version = gameVersion(game), let entry = defaults.dictionary(forKey: "DiscordBattlePassConfirmation"),
              entry["gameVersion"] as? String == version, let date = entry["confirmedAt"] as? Date,
              Date().timeIntervalSince(date) >= 0, Date().timeIntervalSince(date) < 30 * 86400,
              let value = entry["kind"] as? String else { return nil }
        return PassKind(rawValue: value)
    }
    static func confirmPass(_ kind: PassKind?, game: URL, defaults: UserDefaults = .standard) throws {
        guard let kind else { defaults.removeObject(forKey: "DiscordBattlePassConfirmation"); return }
        guard let version = gameVersion(game) else { throw DiscordRPCError.invalidFrame }
        defaults.set(["kind": kind.rawValue, "gameVersion": version, "confirmedAt": Date()], forKey: "DiscordBattlePassConfirmation")
    }

}

enum DiscordRPCError: Error { case unavailable, timeout, invalidFrame, rejected(Int) }

struct DiscordFrame {
    static let maximumPayload = 65_536
    static func header(opcode: UInt32, length: Int) -> Data {
        var a = opcode.littleEndian, b = UInt32(length).littleEndian
        return withUnsafeBytes(of: &a) { Data($0) } + withUnsafeBytes(of: &b) { Data($0) }
    }
    static func decodeHeader(_ bytes: Data) throws -> (UInt32, Int) {
        guard bytes.count == 8 else { throw DiscordRPCError.invalidFrame }
        let a = bytes.prefix(4).enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << ($1.offset * 8) }
        let b = bytes.suffix(4).enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << ($1.offset * 8) }
        guard b <= maximumPayload else { throw DiscordRPCError.invalidFrame }
        return (a, Int(b))
    }
}

// All methods run on the monitor's serial utility queue, never on the game/main thread.
final class DiscordRPC {
    private var fd: Int32 = -1
    deinit { disconnect() }
    func disconnect() { if fd >= 0 { Darwin.close(fd); fd = -1 } }

    static func socketPaths(environment: [String: String] = ProcessInfo.processInfo.environment) -> [String] {
        var roots: [String] = [], paths: [String] = []
        for key in ["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"] {
            if let value = environment[key], value.hasPrefix("/"), !roots.contains(value) { roots.append(value) }
        }
        if !roots.contains("/tmp") { roots.append("/tmp") }
        for root in roots { for n in 0..<10 { paths.append(URL(fileURLWithPath: root).appendingPathComponent("discord-ipc-\(n)").path) } }
        return Array(NSOrderedSet(array: paths)) as? [String] ?? []
    }

    private func wait(_ events: Int16, until deadline: Date) throws {
        while Date() < deadline {
            var p = pollfd(fd: fd, events: events, revents: 0)
            let ms = Int32(max(1, min(200, deadline.timeIntervalSinceNow * 1000)))
            let r = Darwin.poll(&p, 1, ms)
            if r < 0 { if errno == EINTR { continue }; throw DiscordRPCError.unavailable }
            if r > 0 {
                if p.revents & events != 0 { return }
                if p.revents & Int16(POLLERR | POLLHUP | POLLNVAL) != 0 { throw DiscordRPCError.unavailable }
            }
        }
        throw DiscordRPCError.timeout
    }
    private func write(_ bytes: Data, until deadline: Date) throws {
        try bytes.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                try wait(Int16(POLLOUT), until: deadline)
                let n = Darwin.send(fd, raw.baseAddress!.advanced(by: offset), raw.count - offset, 0)
                if n > 0 { offset += n }
                else if n < 0 && [EINTR, EAGAIN, EWOULDBLOCK].contains(errno) { continue }
                else { throw DiscordRPCError.unavailable }
            }
        }
    }
    private func read(_ count: Int, until deadline: Date) throws -> Data {
        var bytes = Data(count: count)
        try bytes.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            var offset = 0
            while offset < count {
                try wait(Int16(POLLIN), until: deadline)
                let n = Darwin.recv(fd, raw.baseAddress!.advanced(by: offset), count - offset, 0)
                if n > 0 { offset += n }
                else if n < 0 && [EINTR, EAGAIN, EWOULDBLOCK].contains(errno) { continue }
                else { throw DiscordRPCError.unavailable }
            }
        }
        return bytes
    }
    private func send(_ opcode: UInt32, _ bytes: Data, until deadline: Date) throws {
        guard bytes.count <= DiscordFrame.maximumPayload else { throw DiscordRPCError.invalidFrame }
        try write(DiscordFrame.header(opcode: opcode, length: bytes.count) + bytes, until: deadline)
    }
    private func response(until deadline: Date, matching: ([String: Any]) -> Bool) throws -> [String: Any] {
        for _ in 0..<64 {
            let (opcode, count) = try DiscordFrame.decodeHeader(read(8, until: deadline))
            let bytes = try read(count, until: deadline)
            if opcode == 3 { try send(4, bytes, until: deadline); continue }
            if opcode == 4 { continue }
            guard opcode == 1,
                  let object = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else {
                throw DiscordRPCError.invalidFrame
            }
            // READY contains account information. Deliberately discard it without logging.
            if matching(object) { return object }
        }
        throw DiscordRPCError.invalidFrame
    }
    func connect(path: String) throws {
        disconnect()
        var st = stat()
        guard lstat(path, &st) == 0, st.st_uid == getuid(), (st.st_mode & S_IFMT) == S_IFSOCK else { throw DiscordRPCError.unavailable }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(path.utf8) + [0]
        guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw DiscordRPCError.unavailable }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in raw.copyBytes(from: pathBytes) }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw DiscordRPCError.unavailable }
        do {
            _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
            guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw DiscordRPCError.unavailable }
            var enabled: Int32 = 1
            _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled)))
            let deadline = Date().addingTimeInterval(2)
            let addressLength = socklen_t(address.sun_len)
            let result = withUnsafePointer(to: &address) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, addressLength) }
            }
            if result != 0 {
                guard errno == EINPROGRESS else { throw DiscordRPCError.unavailable }
                try wait(Int16(POLLOUT), until: deadline)
                var error: Int32 = 0, length = socklen_t(MemoryLayout<Int32>.size)
                guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &length) == 0, error == 0 else { throw DiscordRPCError.unavailable }
            }
            let handshake = try JSONSerialization.data(withJSONObject: ["v": 1, "client_id": FortnitePresence.applicationID])
            try send(0, handshake, until: deadline)
            _ = try response(until: deadline) { $0["cmd"] as? String == "DISPATCH" && $0["evt"] as? String == "READY" }
        } catch { disconnect(); throw error }
    }
    func connectAvailable() throws {
        for path in Self.socketPaths() {
            do { try connect(path: path); return } catch { disconnect() }
        }
        throw DiscordRPCError.unavailable
    }
    func setActivity(pid: pid_t, activity: [String: Any]?) throws {
        let nonce = UUID().uuidString
        let payload: [String: Any] = ["cmd": "SET_ACTIVITY", "args": ["pid": Int(pid), "activity": activity as Any? ?? NSNull()], "nonce": nonce]
        let deadline = Date().addingTimeInterval(2)
        try send(1, JSONSerialization.data(withJSONObject: payload), until: deadline)
        let reply = try response(until: deadline) { $0["nonce"] as? String == nonce }
        if reply["evt"] as? String == "ERROR" {
            throw DiscordRPCError.rejected((reply["data"] as? [String: Any])?["code"] as? Int ?? -1)
        }
        guard reply["cmd"] as? String == "SET_ACTIVITY" else { throw DiscordRPCError.invalidFrame }
    }
}

// Public title metadata only. No Epic login, game cookies, account tokens or
// inferred name-to-playlist table is used. Unknown IDs keep generic presence.
final class FortniteModeNames {
    private let lock = NSLock()
    private var titles: [String: String] = [:]
    private var variants: [String: String] = [:]
    private var requested: [String: Date] = [:]
    private var playlistsRequested = Date.distantPast
    private var tracks: [String:FortnitePresence.Track] = [:]
    private var checkedTrackCache = false
    private var trackRequest = Date.distantPast
    private var catalogDate = Date.distantPast
    private let trackCache: URL?
    private static let catalogURL = URL(string:"https://fortnitecontent-website-prod07.ol.epicgames.com/content/api/pages/fortnite-game/spark-tracks")!
    private let session: URLSession
    private let networkEnabled: Bool
    private let cache: URL?
    private let io = DispatchQueue(label:"local.fnmacinstaller.public-mode-cache")
    static func key(_ value: String) -> String? {
        guard !value.isEmpty, value.utf8.count <= 100,
              value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 95 || $0 == 45 }) else { return nil }
        return value.lowercased()
    }
    static func title(_ value: Any?) -> String? {
        guard let s = value as? String, !s.isEmpty, s.count <= 128,
              s.utf8.count <= 512, !s.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)}) else { return nil }
        let t=s.trimmingCharacters(in:.whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
    static func experience(_ data: Data, code: String) -> String? {
        guard data.count <= 65_536, let d = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              let expected=key(code), let returned=d["code"] as? String, key(returned)==expected else { return nil }
        return title(d["title"])
    }
    static func playlists(_ data: Data) -> [String:String]? {
        guard data.count <= 4_194_304, let d=try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              d["status"] as? Int == 200, let items=d["data"] as? [[String:Any]], items.count <= 8192 else { return nil }
        var result=[String:String]()
        for item in items {
            if let id=item["id"] as? String, let key=key(id), let name=title(item["name"]) { result[key]=name }
        }
        return result
    }
    init(cacheDirectory: URL? = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first?.appendingPathComponent("FnMacInstaller/PublicModeNames"), networkEnabled: Bool = true) {
        self.networkEnabled=networkEnabled
        cache=cacheDirectory?.appendingPathComponent("names-v1.json")
        trackCache=cacheDirectory?.appendingPathComponent("festival-v1.json")
        let config=URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest=5; config.timeoutIntervalForResource=8
        config.httpCookieStorage=nil; config.urlCredentialStorage=nil; config.urlCache=nil
        session=URLSession(configuration:config)
        if let cache, let data=Self.cachedData(cache),
           let d=try? JSONSerialization.jsonObject(with:data) as? [String:Any],
           let saved=d["savedAt"] as? Double, (0...604_800).contains(Date().timeIntervalSince1970-saved) {
            func clean(_ value: Any?) -> [String:String] {
                guard let dict=value as? [String:String], dict.count <= 8192 else {return [:]}
                return dict.reduce(into:[:]) { out,pair in if let k=Self.key(pair.key),let t=Self.title(pair.value){out[k]=t} }
            }
            titles=clean(d["experiences"]);variants=clean(d["playlists"])
        }
    }
    private static func cachedData(_ file:URL)->Data? {
        let fd=Darwin.open(file.path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC)
        guard fd>=0 else{return nil};let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer{try? handle.close()};var st=stat()
        guard fstat(fd,&st)==0,st.st_uid==getuid(),(st.st_mode&S_IFMT)==S_IFREG,st.st_size>=0,st.st_size<=4_194_304 else{return nil}
        return try? handle.read(upToCount:4_194_305)
    }
    static func festivalTracks(_ data: Data) -> [String:FortnitePresence.Track]? {
        guard data.count <= 8_388_608,
              let entries = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              entries.count <= 12000 else { return nil }
        var result = [String:FortnitePresence.Track]()
        for case let value as [String:Any] in entries.values {
            guard let row = value["track"] as? [String:Any], let sn = row["sn"] as? String,
                  let id = key(sn), let name = title(row["tt"]), let artist = title(row["an"]) else { continue }
            var cover: String?
            if let raw = row["au"] as? String, raw.utf8.count <= 256,
               raw.hasPrefix("https://cdn2.unrealengine.com/"),
               let parts = URLComponents(string:raw), parts.host == "cdn2.unrealengine.com",
               parts.user == nil, parts.password == nil, parts.port == nil,
               parts.query == nil, parts.fragment == nil, parts.path != "/" {
                cover = raw
            }
            let length = (row["dn"] as? Int).flatMap { (1...3600).contains($0) ? $0 : nil }
            result[id] = FortnitePresence.Track(title:name,artist:artist,cover:cover,seconds:length)
        }
        return result.isEmpty ? nil : result
    }
    func festivalTrack(_ id: String?) -> FortnitePresence.Track? {
        lock.lock()
        if !checkedTrackCache {
            checkedTrackCache = true
            if let file = trackCache, let data = Self.cachedData(file),
               let rows = Self.festivalTracks(data),
               let date = try? file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,
               date <= Date() {
                tracks = rows
                catalogDate = date
            }
        }
        let value = id.flatMap { tracks[$0] }
        let now = Date()
        let stale = now.timeIntervalSince(catalogDate) >= 21600
        let missing = id != nil && value == nil && now.timeIntervalSince(catalogDate) >= 300
        let fetch = networkEnabled && (stale || missing) && now.timeIntervalSince(trackRequest) >= 60
        if fetch { trackRequest = now }
        lock.unlock()
        if fetch {
            session.dataTask(with:Self.catalogURL) { [weak self] data,response,error in
                guard let self, error == nil, let http = response as? HTTPURLResponse,
                      http.statusCode == 200, http.url?.scheme == "https", http.url?.host == Self.catalogURL.host,
                      let data, let rows = Self.festivalTracks(data) else { return }
                self.lock.lock()
                self.tracks = rows
                self.catalogDate = Date()
                self.lock.unlock()
                guard let file = self.trackCache else { return }
                self.io.async {
                    var entries = [String:Any]()
                    for (id,track) in rows {
                        var fields: [String:Any] = ["sn":id,"tt":track.title,"an":track.artist]
                        fields["au"] = track.cover
                        fields["dn"] = track.seconds
                        entries[id] = ["track":fields]
                    }
                    guard let bytes = try? JSONSerialization.data(withJSONObject:entries), bytes.count <= 4_194_304 else { return }
                    try? FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                    try? bytes.write(to:file,options:.atomic)
                }
            }.resume()
        }
        return value
    }
    private func save() {
        guard let cache else {return}
        lock.lock();let data=try? JSONSerialization.data(withJSONObject:["savedAt":Date().timeIntervalSince1970,"experiences":titles,"playlists":variants]);lock.unlock()
        guard let data, data.count <= 4_194_304 else {return}
        io.async {
            try? FileManager.default.createDirectory(at:cache.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try? data.write(to:cache,options:.atomic)
            try? FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:cache.path)
        }
    }
    func experienceTitle(_ code: String) -> String? {
        guard let id=Self.key(code) else {return nil}
        lock.lock();let value=titles[id]
        let fetch=Date().timeIntervalSince(requested[id] ?? .distantPast) >= (value == nil ? 300 : 3600)
        if fetch && requested.count < 8192 {requested[id]=Date()};let allowed=requested[id] != nil;lock.unlock()
        if fetch && allowed && networkEnabled {
            let url=URL(string:"https://api.fortnite.com/ecosystem/v1/islands/")!.appendingPathComponent(id)
            session.dataTask(with:url) { [weak self] data,response,_ in
                guard let self, (response as? HTTPURLResponse)?.statusCode == 200,
                      response?.url?.host == "api.fortnite.com", let data, let title=Self.experience(data,code:id) else {return}
                self.lock.lock()
                if self.titles.count < 8192 || self.titles[id] != nil {self.titles[id]=title}
                self.lock.unlock();self.save()
            }.resume()
        }
        return value
    }
    func playlistTitle(_ code: String) -> String? {
        guard let id=Self.key(code) else {return nil}
        lock.lock();let value=variants[id]
        let fetch=Date().timeIntervalSince(playlistsRequested) >= (variants.isEmpty ? 300 : 3600)
        if fetch {playlistsRequested=Date()};lock.unlock()
        if fetch && networkEnabled {
            let url=URL(string:"https://fortnite-api.com/v1/playlists?language=en")!
            session.dataTask(with:url) { [weak self] data,response,_ in
                guard let self, (response as? HTTPURLResponse)?.statusCode == 200,
                      response?.url?.host == "fortnite-api.com", let data, let values=Self.playlists(data) else {return}
                self.lock.lock();self.variants=values;self.lock.unlock();self.save()
            }.resume()
        }
        return value
    }
}

// Streams bounded chunks; retains only selected public IDs and mode/phase/count metadata.
final class FortnitePresenceLog {
    private(set) var context = FortnitePresence.Context()
    var phase: FortnitePresence.Phase {
        get { context.phase }
        set { context.phase = newValue }
    }
    private let started: Date
    private let timestamp: DateFormatter
    private var url: URL?
    private var offset: UInt64 = 0
    private var identity: UInt64?
    private var prefix = Data()
    private var partial = Data()
    private var skippingLongLine = false
    private var nextLocationAttempt = Date.distantPast
    private let locateLog: () -> URL?
    private let locationRetry: TimeInterval
    private var expressions: [String: NSRegularExpression] = [:]
    private var selectedExperience: String?
    private(set) var inFestival = false
    private var songGameplay = false
    private var pendingSong: String?
    private var activeSong: (id:String, start:Date)?
    private let festivalTrack: (String?) -> FortnitePresence.Track?
    private var selectedPlaylist: String?
    private let experienceTitle: (String)->String?
    private let playlistTitle: (String)->String?
    // Only a bounded, ephemeral coordinator token, never published or logged.
    private var queuedClient: String?
    init(started: Date, logURL: URL? = nil, logLocator: (() -> URL?)? = nil,
         experienceTitle: @escaping (String)->String? = {_ in nil}, playlistTitle: @escaping (String)->String? = {_ in nil},
         festivalTrack: @escaping (String?) -> FortnitePresence.Track? = { _ in nil }) {
        self.started = started
        self.url = logURL
        self.locateLog = logLocator ?? { Self.locate() }
        self.locationRetry = logLocator == nil ? 30 : 1
        self.experienceTitle=experienceTitle;self.playlistTitle=playlistTitle
        self.festivalTrack = festivalTrack
        timestamp = DateFormatter()
        timestamp.locale = Locale(identifier: "en_US_POSIX")
        timestamp.timeZone = TimeZone(secondsFromGMT: 0)
        timestamp.dateFormat = "yyyy.MM.dd-HH.mm.ss:SSS"
    }
    private func endSong() {
        activeSong = nil
        pendingSong = nil
        context.performance = nil
    }
    private func resetFestival() {
        endSong()
        songGameplay = false
        inFestival = false
    }
    private func resetState() {
        resetFestival()
        context = FortnitePresence.Context(); selectedExperience = nil;selectedPlaylist=nil; queuedClient = nil
    }
    private func capture(_ pattern: String, _ text: String) -> String? {
        if expressions[pattern] == nil { expressions[pattern] = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) }
        guard let expression = expressions[pattern],
              let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
    private func playlist(_ value: String) {
        guard let id=FortniteModeNames.key(value) else {return}
        if selectedPlaylist != id {context.squadCapacity=nil;context.partyCapacity=nil}
        selectedPlaylist=id;refreshNames()
    }
    private func experience(_ value:String) {
        guard let id=FortniteModeNames.key(value) else {return}
        if let previous=selectedExperience, previous != id {
            selectedPlaylist=nil;context.squadCapacity=nil;context.partyCapacity=nil
        }
        selectedExperience=id;refreshNames()
    }
    func refreshNames() {
        context.modeName=selectedExperience.flatMap { FortniteModeNames.title(experienceTitle($0)) }
        context.variantName=selectedPlaylist.flatMap { FortniteModeNames.title(playlistTitle($0)) }
        if inFestival && context.modeName == nil && context.variantName == nil { context.variantName = "Festival Main Stage" }
    }
    private func refreshTrack() {
        context.performance = nil
        guard inFestival, phase == .match else { return }
        let track = festivalTrack(activeSong?.id)
        if let activeSong, let track, songGameplay {
            context.performance = .init(track:track,started:activeSong.start)
        }
    }
    private func beginSong(_ id: String, at date: Date) {
        guard songGameplay else { return }
        pendingSong = nil
        guard activeSong?.id != id else { return }
        activeSong = (id,date)
        refreshTrack()
    }
    private func festivalEvent(_ line:String, at date:Date) {
        guard let bracket = line.dropFirst(25).firstIndex(of:"]") else { return }
        let event = String(line[line.index(after:bracket)...])
        if event.hasPrefix("LogPilgrimQuickplayStateMachine:"),
           let state = capture(#"\b(Entering|Leaving) Pilgrim Quickplay state EPilgrimQuickplayState::"#, event),
           let name = capture(#"EPilgrimQuickplayState::([A-Za-z0-9_]+)\b"#, event) {
            if state == "Entering" {
                if !inFestival {
                    inFestival = true
                    context.matchStarted = date
                    phase = .match
                    queuedClient = nil
                    refreshNames()
                }
                if name != "SongGameplay" { endSong() }
                songGameplay = name == "SongGameplay"
            } else if name == "SongGameplay" {
                songGameplay = false
                endSong()
            }
            return
        }
        guard inFestival, phase == .match else { return }
        if event.hasPrefix("LogPilgrimMusicBattle:"),
           let code = capture(#"received song to play: ([a-z0-9_-]{1,100})(?:\s|$)"#,event) {
            pendingSong = FortniteModeNames.key(code)
            return
        }
        guard songGameplay else { return }
        if event.hasPrefix("LogSparksSongPlayerPlayCoordinator:"),
                  event.contains("Starting to play song at time:"), let pendingSong {
            beginSong(pendingSong,at:date)
        } else if event.hasPrefix("LogSparksMediaStreamer:"),
                  let code = capture(#"^LogSparksMediaStreamer:\s*(?:Display:\s*)?(?:\[[a-f0-9]+\]\s*)?(?:Playing|Stopping) song ([a-z0-9_-]{1,100})(?:\s|,|$)"#,event),
                  let id = FortniteModeNames.key(code) {
            if event.contains("Playing song ") {
                beginSong(id,at:date)
            } else {
                if id == pendingSong { pendingSong = nil }
                if id == activeSong?.id { activeSong = nil;context.performance = nil }
            }
        }
    }
    func consume(_ line: String) {
        let festival = line.contains("LogPilgrimQuickplayStateMachine:") || line.contains("LogSparksMediaStreamer:") ||
            line.contains("LogPilgrimMusicBattle:") || line.contains("LogSparksSongPlayerPlayCoordinator:")
        let interesting = festival || line.contains("LogLoad: LoadMap:") || line.contains("LogWorld: Bringing World ") ||
            line.contains("LogFortMatchSettings:") || line.contains("LogMatchmaking:") ||
            line.contains("LogFortPreloadManager: OnPreloadStarted Product.BR [") ||
            (line.contains("LogFort: PLAYLIST:") && line.contains("PlaylistName is "))
        guard interesting, line.utf8.count <= 4096,
              line.hasPrefix("["), let close = line.firstIndex(of: "]"),
              line.distance(from: line.startIndex, to: close) == 24,
              let date = timestamp.date(from: String(line[line.index(after: line.startIndex)..<close])),
              date >= started.addingTimeInterval(-1), date <= Date().addingTimeInterval(60) else { return }
        if festival { festivalEvent(line,at:date);return }
        if line.contains("LogFortMatchSettings: LogClientMatchSettings:") {
            if let link = capture(#"link ([A-Za-z0-9_-]{1,100})\b"#, line) {
                experience(link)
            }
            if let value = capture(#"PlayersPerSquad=(\d+)\["#, line), let count = Int(value), (1...4).contains(count) { context.squadCapacity = count }
            if let value = capture(#"MaxPartySize=(\d+)\["#, line), let count = Int(value), (1...16).contains(count) { context.partyCapacity = count }
        }
        if line.contains("LogFortPreloadManager: OnPreloadStarted Product.BR ["),
           let value = capture(#"OnPreloadStarted Product\.BR \[([A-Za-z0-9_]{1,100})\]"#, line) { playlist(value) }
        if line.contains("LogFort: PLAYLIST:"), let value = capture(#"PlaylistName is ([A-Za-z0-9_]{1,100})\b"#, line) { playlist(value) }
        if line.contains("LogMatchmaking:") {
            if line.contains("][squadfill_source]"), let value = capture(#"LinkCode \[([A-Za-z0-9_-]{1,100})\]"#, line) {
                if value.lowercased().hasPrefix("playlist_") {playlist(value)} else {experience(value)}
            }
            if line.contains("][init_succeeded]"), line.contains("[MemberCoordinator:"),
               let members = capture(#"GroupMembers=\[([^\]]{1,2000})\]"#, line),
               let regex = try? NSRegularExpression(pattern: #"\bMCP:\d+\s*\("#) {
                let count = regex.numberOfMatches(in: members, range: NSRange(members.startIndex..., in: members))
                if (1...16).contains(count) { context.partySize = count }
            }
            if let client = capture(#"\[MatchmakingClient:([A-Za-z0-9_-]{1,80})\]"#, line)?.lowercased() {
                if line.contains("][register]"), phase != .match { queuedClient = client; phase = .queued }
                if line.contains("][client_match_assigned]"), [.playing, .lobby, .queued, .joining].contains(phase),
                   queuedClient == nil || queuedClient == client { queuedClient = client; phase = .joining }
                // An unregister after assignment is normal travel cleanup, not cancellation.
                if line.contains("][unregister]"), phase == .queued, queuedClient == client {
                    queuedClient = nil; phase = .lobby; context.matchStarted = nil
                }
            }
            if line.contains("[MemberCoordinator:"), line.contains("][shutdown_await_canceled]"),
               line.contains("BarrierId=[ReadyUp]"), [.queued, .joining].contains(phase) {
                queuedClient = nil; phase = .lobby; context.matchStarted = nil
            }
        }
        if line.contains("LogLoad: LoadMap:") { resetFestival();phase = .loading; context.matchStarted = nil }
        if line.contains("LogWorld: Bringing World ") && line.contains(" up for play") {
            if line.contains("/Game/Maps/Frontend.") { resetFestival();phase = .lobby; context.matchStarted = nil; queuedClient = nil }
            else if let range = line.range(of: "LogWorld: Bringing World ") {
                let map = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
                if map.hasPrefix("/SparksLobby/Map/") {
                    if !inFestival { resetFestival();inFestival = true;context.matchStarted = date }
                    phase = .match;queuedClient = nil;refreshNames()
                } else if map.hasPrefix("/"), map.contains("/Maps/"), !map.hasPrefix("/Engine/"), !map.hasPrefix("/Temp/") {
                    if phase != .match || inFestival { context.matchStarted = date }
                    resetFestival()
                    phase = .match; queuedClient = nil
                }
            }
        }
    }
    static func locate(containers: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers")) -> URL? {
        let manager = FileManager.default
        let candidates = (try? manager.contentsOfDirectory(at: containers, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles])) ?? []
        var matches: [URL] = []
        for candidate in candidates {
            let values = try? candidate.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true,
                  let data = try? Data(contentsOf: candidate.appendingPathComponent(".com.apple.containermanagerd.metadata.plist")), data.count < 1_048_576,
                  let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  info["MCMMetadataIdentifier"] as? String == "com.epicgames.FortniteGame" else { continue }
            let log = candidate.appendingPathComponent("Data/Documents/FortniteGame/Saved/Logs/FortniteGame.log")
            if manager.isReadableFile(atPath: log.path) { matches.append(log) }
        }
        // Multiple containers are ambiguous; use generic presence rather than another copy's state.
        return matches.count == 1 ? matches.first : nil
    }
    // Most lines during travel are Metal/asset messages. Scan bytes before
    // allocating Strings; keep the normal parser authoritative for candidate lines.
    private static let rpcCategories: [StaticString] = [
        "LogLoad:", "LogWorld:", "LogFortMatchSettings:", "LogMatchmaking:",
        "LogFortPreloadManager:", "LogFort:", "LogPilgrimQuickplayStateMachine:", "LogSparksMediaStreamer:",
        "LogPilgrimMusicBattle:", "LogSparksSongPlayerPlayCoordinator:"
    ]
    private func consumeBytes(_ p: UnsafeRawPointer, _ n: Int) {
        guard n >= 26, n <= 4096, p.load(as: UInt8.self) == 91 else {return}
        var i = 25
        while i < n, let hit = memchr(p.advanced(by:i), 76, n-i) {
            let left = n - p.distance(to:hit)
            for prefix in Self.rpcCategories where left >= prefix.utf8CodeUnitCount {
                if memcmp(hit,prefix.utf8Start,prefix.utf8CodeUnitCount) == 0 {
                    if let line=String(bytes:UnsafeRawBufferPointer(start:p,count:n),encoding:.utf8) {consume(line)}
                    return
                }
            }
            i = n-left+1
        }
    }
    private func scanChunk(_ data: Data) {
        data.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            guard let base=raw.baseAddress else {return}
            var i=0
            while i < raw.count {
                let p=base.advanced(by:i), end=memchr(p,10,raw.count-i)
                let n=end.map {p.distance(to:$0)} ?? (raw.count-i)
                if !skippingLongLine, partial.count+n <= 4096 {
                    if partial.isEmpty && end != nil {consumeBytes(p,n)}
                    else {
                        partial.append(p.assumingMemoryBound(to:UInt8.self),count:n)
                        if end != nil {
                            partial.withUnsafeBytes { (b:UnsafeRawBufferPointer) in
                                if let line=b.baseAddress {consumeBytes(line,b.count)}
                            }
                        }
                    }
                } else {skippingLongLine=true}
                if end == nil {break}
                partial.removeAll(keepingCapacity:true);skippingLongLine=false;i+=n+1
            }
        }
    }
    func update() -> FortnitePresence.Phase {
        defer {
            refreshNames()
            refreshTrack()
            if let song = context.performance, let seconds = song.track.seconds,
               Date().timeIntervalSince(song.started) > Double(seconds) + 30 { endSong() }
        }
        if url == nil && Date() >= nextLocationAttempt {
            url = locateLog(); nextLocationAttempt = Date().addingTimeInterval(locationRetry)
        }
        guard let url else { resetState(); return phase }
        var st = stat()
        guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_uid == getuid(), st.st_size >= 0 else {
            self.url = nil; resetState(); return phase
        }
        let descriptor = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { resetState(); return phase }
        var opened = stat()
        guard fstat(descriptor, &opened) == 0, opened.st_ino == st.st_ino,
              opened.st_dev == st.st_dev, opened.st_uid == getuid(), (opened.st_mode & S_IFMT) == S_IFREG else {
            Darwin.close(descriptor); resetState(); return phase
        }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        do {
            let inode = UInt64(opened.st_ino), size = UInt64(max(0, opened.st_size))
            let head = try file.read(upToCount: 512) ?? Data()
            let prefixChanged = !prefix.isEmpty && !head.starts(with: prefix)
            if identity != inode || size < offset || prefixChanged {
                identity = inode
                // Startup can produce several MB between polls. Do not skip the world event
                // by jumping to the last 256 KB. Catch up incrementally, capped at 64 MB.
                offset = size > 67_108_864 ? size - 67_108_864 : 0
                partial.removeAll(); skippingLongLine = offset != 0; resetState()
            }
            prefix = head
            try file.seek(toOffset: offset)
            // At most 8 MB per poll, in 256 KB reads. Old-launch timestamps are discarded.
            for _ in 0..<32 {
                guard offset < size else { break }
                let data = try file.read(upToCount: Int(min(262_144, size - offset))) ?? Data()
                if data.isEmpty { break }
                offset += UInt64(data.count)
                scanChunk(data)
            }
        } catch { resetState(); return phase }
        return phase
    }
}

final class DiscordPollingActivity {
    static let options: ProcessInfo.ActivityOptions = .userInitiatedAllowingIdleSystemSleep
    private var token: NSObjectProtocol?
    private let begin: (ProcessInfo.ActivityOptions, String) -> NSObjectProtocol
    private let end: (NSObjectProtocol) -> Void
    init(begin: @escaping (ProcessInfo.ActivityOptions, String) -> NSObjectProtocol = { ProcessInfo.processInfo.beginActivity(options:$0,reason:$1) },
         end: @escaping (NSObjectProtocol) -> Void = { ProcessInfo.processInfo.endActivity($0) }) { self.begin=begin;self.end=end }
    func start() { if token == nil { token=begin(Self.options,"Keep Fortnite presence current while the game is running") } }
    func stop() { if let token { self.token=nil;end(token) } }
    deinit { stop() }
}

final class DiscordPresenceMonitor {
    private let queue = DispatchQueue(label: "local.fnmacinstaller.discord", qos: .utility)
    private let app: NSRunningApplication
    private let started: Date
    private var lock: Int32
    private let log: FortnitePresenceLog
    private let modeNames: FortniteModeNames
    private var monitoring = false
    private var timer: Timer?
    private var rpc: DiscordRPC?
    private var previous: FortnitePresence.Context?
    private var lastSent = Date.distantPast
    private var nextConnect = Date.distantPast
    private var closed = false
    private let pollingActivity = DiscordPollingActivity()
    private let diagnostics: (String) -> Void
    private var lastDiagnostic = Date.distantPast
    init?(app: NSRunningApplication, lockDirectory: URL, logLocator: (() -> URL?)? = nil, diagnostics: @escaping (String) -> Void = { _ in }) {
        self.app = app
        self.diagnostics = diagnostics
        self.started = app.launchDate ?? Date()
        let names=FortniteModeNames()
        self.modeNames=names
        self.log = FortnitePresenceLog(started: started, logLocator: logLocator,
            experienceTitle:{names.experienceTitle($0)}, playlistTitle:{names.playlistTitle($0)},
            festivalTrack:{names.festivalTrack($0)})
        let path = lockDirectory.appendingPathComponent("discord-\(app.processIdentifier)-\(Int(started.timeIntervalSince1970)).lock").path
        lock = Darwin.open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard lock >= 0 else { return nil }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { Darwin.close(lock); lock = -1; return nil }
    }
    deinit { if lock >= 0 { Darwin.close(lock) } }
    static func performOnMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread { action() }
        else { DispatchQueue.main.async(execute: action) }
    }
    func start() {
        Self.performOnMain { [self] in begin() }
    }
    private func begin() {
        precondition(Thread.isMainThread)
        guard !monitoring else { return }
        monitoring = true
        pollingActivity.start()
        tick()
    }
    private func schedulePoll(after interval:TimeInterval) {
        guard monitoring else { return }
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.tick() }
        self.timer = timer
        RunLoop.main.add(timer,forMode:.common)
    }
    private func tick() {
        if app.isTerminated {
            monitoring = false
            timer?.invalidate(); timer = nil
            pollingActivity.stop()
            queue.async { [self] in
                closed = true
                if let rpc {
                    do { try rpc.setActivity(pid: app.processIdentifier, activity: nil); print("DISCORD_RPC_CLEARED_ACK"); fflush(stdout) }
                    catch { print("DISCORD_RPC_DISCONNECTED"); fflush(stdout) }
                }
                rpc?.disconnect(); rpc = nil
                DispatchQueue.main.async { exit(0) }
            }
            return
        }
        queue.async { [self] in
            guard !closed else { return }
            _ = log.update()
            let interval:TimeInterval = log.inFestival ? 1 : 5
            defer {
                DispatchQueue.main.async { [weak self] in self?.schedulePoll(after:interval) }
            }
            var context = log.context
            if context.performance == nil, let game = app.bundleURL { context.pass = FortnitePresence.confirmedPass(game: game) }
            if rpc == nil && Date() >= nextConnect {
                let connection = DiscordRPC()
                do { try connection.connectAvailable(); rpc = connection; previous = nil }
                catch { nextConnect = Date().addingTimeInterval(30); return }
            }
            let changed = context.performance != nil ? previous?.performance != context.performance : previous != context
            guard let rpc, changed || Date().timeIntervalSince(lastSent) >= 20 else { return }
            do {
                try rpc.setActivity(pid: app.processIdentifier, activity: FortnitePresence.activity(context: context, started: started))
                if previous != context { print("DISCORD_RPC_ACK=" + context.phase.rawValue + " MODE=" + (context.modeName ?? context.variantName ?? "Unknown") + " PASS=" + (context.pass?.rawValue ?? "Unknown")); fflush(stdout) }
                if previous != context || Date().timeIntervalSince(lastDiagnostic) >= 60 {
                    let nowPlaying = context.performance == nil ? "" : " festivalSong=active"
                    diagnostics("RPC_ACK phase=" + context.phase.rawValue + " mode=" + (context.modeName ?? context.variantName ?? "Unknown") + nowPlaying)
                    lastDiagnostic = Date()
                }
                previous = context; lastSent = Date()
            } catch {
                rpc.disconnect(); self.rpc = nil; nextConnect = Date().addingTimeInterval(30)
                print("DISCORD_RPC_DEFERRED"); fflush(stdout)
            }
        }
    }
}
