import SwiftUI
import AVFoundation
import CryptoKit
import JavaScriptCore

struct Song: Codable, Identifiable, Hashable {
    var id: String
    var title = "", artist = "", album = "", genre = ""
    var year = 0
    var duration = 0.0, bpm = 0.0
    var favorite = false
    var file: String?, cover: String?, lyrics: String?, group: String?, link: String?
    var media:String?
    var language:String?
    var downloadAllowed:Bool?
    var licenseLink:String?
    var download:URL?{
        guard file==nil,downloadAllowed==true,let stream else{return nil}
        if id.hasPrefix("commons:wm-"){return stream}
        if id.hasPrefix("audius:"){return URL(string:"https://api.audius.co/v1/tracks/"+String(id.dropFirst(7))+"/download?app_name=Auralis")}
        return nil
    }
    var aliases: [String] = []
    var display: String { title.isEmpty ? "Titre à retrouver · " + String(id.prefix(8)) : title }
    var subtitle: String {
        [artist,album,genre,year > 0 ? "\(year)" : ""].filter { !$0.isEmpty }.joined(separator:" · ")
    }
    var localURL: URL? { file.map { Library.music.appendingPathComponent($0) } }
    var stream: URL? {
        if id.range(of:"^audius:[A-Za-z0-9]{3,32}$",options:.regularExpression) != nil {
            return URL(string:"https://api.audius.co/v1/tracks/\(id.dropFirst(7))/stream?app_name=Auralis&preview=false")
        }
        if id.range(of:"^jamendo:jm-[1-9][0-9]{0,12}$",options:.regularExpression) != nil {
            return URL(string:"https://prod-1.storage.jamendo.com/?trackid=\(id.dropFirst(11))&format=mp32")
        }
        if id.hasPrefix("commons:wm-"),let media,let url=URL(string:media),url.scheme=="https",url.host=="upload.wikimedia.org",url.path.hasPrefix("/wikipedia/commons/"),FileImport.formats.contains(url.pathExtension.lowercased()){ return url }
        return nil
    }
    var playable: Bool { file != nil || stream != nil }
    func matches(_ q:String) -> Bool { q.isEmpty || (display+" "+subtitle+" "+(group ?? "")).localizedStandardContains(q) }
}
struct Playlist: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var name: String
    var kind = "Perso"
    var trackIds: [String]
    var detail: String?
}
struct CollectionDB: Codable {
    var tracks:[Song] = []
    var playlists:[Playlist] = []
    var automix = true
}
struct Message: LocalizedError {
    var text:String
    init(_ text:String){self.text=text}
    var errorDescription:String? {text}
}
extension Data {
    var hexDigest:String { SHA256.hash(data:self).map{String(format:"%02x",$0)}.joined() }
}
final class Rules {
    let context = JSContext()!
    init(){
        for file in ["Automix","Mixes","Library"] {
            if let url=Bundle.main.url(forResource:file,withExtension:"txt"), let code=try? String(contentsOf:url,encoding:.utf8){
                context.evaluateScript(code)
            }
        }
    }
    func call<T:Encodable,U:Decodable>(_ name:String, _ payload:T) throws -> U {
        let input=String(decoding:try JSONEncoder().encode(payload),as:UTF8.self)
        context.exception=nil
        let result=context.objectForKeyedSubscript(name)?.call(withArguments:[input])?.toString()
        guard context.exception == nil, let output=result?.data(using:.utf8) else {
            throw Message("Fichier illisible. Choisis l’export JSON Auralis ou Lyra, sans la page de connexion.")
        }
        return try JSONDecoder().decode(U.self,from:output)
    }
}
enum FileImport {
    static let formats=["mp3","m4a","aac","wav","aiff","aif","caf","flac"]
    static func scan(_ source:URL, name:String, group:String?, legacy:Bool=false, expected:String?=nil) throws -> Song {
        let ext=(name as NSString).pathExtension.lowercased()
        guard formats.contains(ext) else {throw Message("Format non pris en charge.")}
        let handle=try FileHandle(forReadingFrom:source)
        defer {try? handle.close()}
        var hash=SHA256()
        while let chunk=try handle.read(upToCount:1024*1024),!chunk.isEmpty{hash.update(data:chunk)}
        let id=hash.finalize().map{String(format:"%02x",$0)}.joined()
        if let expected,expected != id{throw Message("Copie incomplète. Relance le transfert.")}
        let file=legacy ? name : id+"."+ext
        let url=Library.music.appendingPathComponent(file)
        if !FileManager.default.fileExists(atPath:url.path) {
            let tmp=Library.music.appendingPathComponent("."+UUID().uuidString)
            defer {try? FileManager.default.removeItem(at:tmp)}
            try FileManager.default.copyItem(at:source,to:tmp)
            try FileManager.default.moveItem(at:tmp,to:url)
        }
        let asset=AVURLAsset(url:url)
        let tags=asset.commonMetadata
        func field(_ key:AVMetadataKey)->String {
            tags.first(where:{$0.commonKey==key})?.stringValue?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
        }
        let stem=(name as NSString).deletingPathExtension
        let parts=stem.components(separatedBy:" - ")
        var track=Song(id:id)
        track.title=field(.commonKeyTitle)
        track.artist=field(.commonKeyArtist)
        if track.title.isEmpty {track.title=parts.count>1 ? parts.dropFirst().joined(separator:" - ") : stem}
        if track.artist.isEmpty && parts.count>1 {track.artist=parts[0]}
        track.album=field(.commonKeyAlbumName)
        track.year=Int(field(.commonKeyCreationDate).prefix(4)) ?? 0
        track.file=file
        track.group=group
        let duration=asset.duration.seconds
        track.duration=duration.isFinite && duration>0 ? duration:0
        for tag in asset.metadata {
            let key=tag.identifier?.rawValue.components(separatedBy:"/").last ?? ""
            switch key {
            case "TCON","©gen","gnre": track.genre=tag.stringValue ?? ""
            case "TYER","TDRC","©day": track.year=Int((tag.stringValue ?? "").prefix(4)) ?? track.year
            case "TLAN","lang": track.language=tag.stringValue.map{String($0.prefix(3)).lowercased()}
            case "TBPM","tmpo": track.bpm=Double(tag.stringValue ?? "") ?? 0
            case "USLT","©lyr": track.lyrics=tag.stringValue.map{String($0.prefix(30000))}
            default:break
            }
        }
        if !track.bpm.isFinite{track.bpm=0}
        if let art=tags.first(where:{$0.commonKey == .commonKeyArtwork})?.dataValue, art.count<15_000_000,
           let img=UIImage(data:art)?.preparingThumbnail(of:CGSize(width:650,height:650)), let data=img.jpegData(compressionQuality:0.85) {
            let cover=id+".jpg"
            do {try data.write(to:Library.storage.appendingPathComponent(cover),options:.atomic);track.cover=cover} catch {}
        }
        if legacy {track.favorite=UserDefaults.standard.stringArray(forKey:"favorites")?.contains(name) == true}
        return track
    }
}
@MainActor final class Library:ObservableObject {
    static let shared=Library()
    nonisolated static let music=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Music",isDirectory:true)
    nonisolated static let storage=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Auralis",isDirectory:true)
    let database=storage.appendingPathComponent("library.json")
    let rules=Rules()
    let player=Player()
    @Published var db=CollectionDB()
    @Published var mixes:[Playlist]=[]
    @Published var status=""
    @Published var notice:String?
    @Published var pc:Computer?
    @Published var exportNames=[String]()
    @Published var remote:[Entry]=[]
    @Published var stop=false
    var index=[String:Int]()
    var available:[Song]{db.tracks.filter{$0.file != nil}}
    var busy:Bool{!status.isEmpty}
    private var protectedDB=false
    init(){
        player.onLocalPlay={ [weak self] song in
            guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"]==nil else{return}
            Task{ @MainActor in
                var t=song
                t.lyrics=self?.song(song.id)?.lyrics ?? t.lyrics
                OfflineLyrics.shared.enqueue(t)
            }
        }
        do{
            for url in [Library.music,Library.storage]{try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)}
            if FileManager.default.fileExists(atPath:database.path){
                db=try JSONDecoder().decode(CollectionDB.self,from:Data(contentsOf:database))
                for i in db.tracks.indices {
                    if let url=db.tracks[i].localURL,!FileManager.default.fileExists(atPath:url.path){db.tracks[i].file=nil}
                }
            }
            refresh()
            let seen=Set(db.tracks.compactMap{$0.file})
            let old=try FileManager.default.contentsOfDirectory(at:Library.music,includingPropertiesForKeys:nil,options:.skipsHiddenFiles).filter{!seen.contains($0.lastPathComponent)&&FileImport.formats.contains($0.pathExtension.lowercased())}
            if !old.isEmpty{loadFiles(old,legacy:true)}
        }catch{protectedDB=true;notice="Lecture de la bibliothèque impossible. La sauvegarde reste intacte. "+error.localizedDescription}
    }
    func song(_ id:String)->Song? { guard let i=index[id] else{return nil};return db.tracks[i] }
    func songs(_ p:Playlist)->[Song]{p.trackIds.compactMap{song($0)}}
    func refresh(){
        index=Dictionary(db.tracks.enumerated().map{($0.element.id,$0.offset)},uniquingKeysWith:{a,_ in a})
        player.automix=db.automix
        mixes=(try? rules.call("discover",db)) ?? []
    }
    func save(_ rebuild:Bool=true){
        if rebuild {refresh()}
        guard !protectedDB else{notice="Sauvegarde protégée. Impossible d’enregistrer.";return}
        do{try JSONEncoder().encode(db).write(to:database,options:.atomic)}catch{notice="Échec de l’enregistrement. "+error.localizedDescription}
    }
    @discardableResult func insertNew(_ list: Playlist) -> Bool {
        guard !protectedDB else { notice = "Sauvegarde protégée. Ta liste reste dans l’aperçu."; return false }
        var copy = db
        copy.playlists.insert(list, at: 0)
        do {
            try JSONEncoder().encode(copy).write(to: database, options: .atomic)
            db = copy
            refresh()
            return true
        } catch {
            notice = "Échec de l’enregistrement. " + error.localizedDescription
            return false
        }
    }
    func update(_ p:Playlist){
        if let i=db.playlists.firstIndex(where:{$0.id==p.id}) {db.playlists[i]=p}
        else {db.playlists.insert(p,at:0)}
        save()
    }
    func remember(_ t:Song){
        if index[t.id]==nil {db.tracks.append(t);save()}
    }
    func heart(_ t:Song){
        remember(t)
        if let i=index[t.id] {db.tracks[i].favorite.toggle();save()}
    }
    func attach(_ t:Song,to p:Playlist){
        remember(t);var copy=p
        if !copy.trackIds.contains(t.id){copy.trackIds.append(t.id);update(copy)}
    }
    func replace(_ missing:Song,with t:Song){
        guard let i=index[t.id],missing.file==nil else{return}
        db.tracks[i].aliases.append(contentsOf:[missing.id]+missing.aliases)
        if missing.favorite {db.tracks[i].favorite=true}
        for j in db.playlists.indices{db.playlists[j].trackIds=db.playlists[j].trackIds.map{$0==missing.id ? t.id:$0}}
        db.tracks.removeAll{$0.id==missing.id};save()
    }
    struct Batch:Encodable {let db:CollectionDB;let audio:[Song];let exports:[String]}
    func merge(_ tracks:[Song],_ json:[String]=[]) throws {
        guard !protectedDB else{throw Message("Bibliothèque protégée")}
        let next:CollectionDB=try rules.call("merge",Batch(db:db,audio:tracks,exports:json))
        db=next;save(false)
        index=Dictionary(db.tracks.enumerated().map{($0.element.id,$0.offset)},uniquingKeysWith:{a,_ in a})
        player.automix=db.automix
    }
    nonisolated static func enumerate(_ roots:[URL])->[(URL,String?)]{
                var files=[(URL,String?)]()
                for url in roots{
                    if (try? url.resourceValues(forKeys:[.isDirectoryKey]).isDirectory) == true {
                        if let paths=FileManager.default.enumerator(at:url,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles,.skipsPackageDescendants]){
                            for case let file as URL in paths where FileImport.formats.contains(file.pathExtension.lowercased()){
                                guard let info=try? file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),info.isRegularFile==true,info.isSymbolicLink != true else{continue}
                                let parent=file.deletingLastPathComponent().path
                                files.append((file,parent==url.path ? url.lastPathComponent : String(parent.dropFirst(url.path.count+1))))
                            }
                        }
                    }else{files.append((url,nil))}
                }
                return files.sorted{$0.0.path.localizedStandardCompare($1.0.path) == .orderedAscending}
    }
    func loadFiles(_ roots:[URL],legacy:Bool=false){
        guard !busy,!roots.isEmpty else{return}
        status="Préparation…";stop=false
        Task {
            let scoped=roots.filter{$0.startAccessingSecurityScopedResource()}
            defer {scoped.forEach{$0.stopAccessingSecurityScopedResource()};status="";refresh()}
            let inputs=await Task.detached(priority:.userInitiated){Library.enumerate(roots)}.value
            var batch=[Song](),errors=0,last=""
            for (i,pair) in inputs.enumerated(){
                if stop{break}
                let (url,group)=pair
                status="Import · \(i+1) / \(inputs.count)"
                do{
                    if FileImport.formats.contains(url.pathExtension.lowercased()){
                        let t=try await Task.detached(priority:.userInitiated){try FileImport.scan(url,name:url.lastPathComponent,group:group,legacy:legacy)}.value
                        batch.append(t)
                        if batch.count>=60 {try merge(batch);batch=[]}
                    }else{
                        let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                        guard size<50_000_000 else{throw Message("Export trop volumineux.")}
                        try merge([],[try String(contentsOf:url,encoding:.utf8)])
                    }
                }catch{errors+=1;last=error.localizedDescription}
            }
            do{if !batch.isEmpty{try merge(batch)}}catch{errors+=1;last=error.localizedDescription}
            if !legacy || errors>0 {report(errors,last)}
        }
    }
    func report(_ errors:Int,_ last:String){
        let absent=db.tracks.filter{!$0.playable}.count
        notice="\(available.count) titres hors ligne · \(db.playlists.count) playlists"+(absent>0 ? "\n\(absent) titres à associer à un fichier.":"")+(errors>0 ? "\n\(errors) erreur(s). "+last:"")+(stop ? "\nTransfert arrêté.":"")
    }
    struct Request:Encodable {let db:CollectionDB;let query:String;let hints:String}
    func selection(_ text:String,hints:String)->[Song]{
        let ids:[String]=(try? rules.call("recommend",Request(db:db,query:text,hints:hints))) ?? []
        return ids.compactMap{song($0)}
    }
}
