import SwiftUI
import Foundation

private final class LyricsPolicy:NSObject,URLSessionTaskDelegate,@unchecked Sendable{
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void){completionHandler(nil)}
}

@MainActor final class OfflineLyrics:ObservableObject {
    static let shared=OfflineLyrics()
    struct Match:Decodable {
        let trackName:String?,name:String?,artistName:String?,duration:Double?,instrumental:Bool?
        let syncedLyrics:String?,plainLyrics:String?
    }
    struct Entry:Codable {let text:String;let retry:Date?}
    typealias Fetch=(URLRequest) async throws -> (Data,HTTPURLResponse)
    private let folder:URL
    private let fetch:Fetch
    private let prefs:UserDefaults
    private var running=false,queued:(Song,Bool)?
    private var inFlight=""
    private var generation=0
    private var lastRequest=Date.distantPast
    @Published var automatic:Bool {
        didSet{
            prefs.set(automatic,forKey:"lyricsAuto41")
            if !automatic{stopBatch();queued=nil;generation+=1;inFlight="";state="";revision+=1}
        }
    }
    @Published private(set) var revision=0
    private var focus="",state=""
    init(folder:URL?=nil,prefs:UserDefaults = .standard,fetch:Fetch?=nil){
        self.folder=folder ?? Library.storage.appendingPathComponent("LRCLIB",isDirectory:true)
        self.prefs=prefs
        self.automatic=prefs.object(forKey:"lyricsAuto41") as? Bool ?? true
        self.fetch=fetch ?? { request in
            let cfg=URLSessionConfiguration.ephemeral
            cfg.httpCookieStorage=nil;cfg.urlCache=nil;cfg.timeoutIntervalForResource=18
            let session=URLSession(configuration:cfg,delegate:LyricsPolicy(),delegateQueue:nil)
            defer{session.finishTasksAndInvalidate()}
            let (data,response)=try await session.data(for:request)
            guard let http=response as? HTTPURLResponse,data.count<=4194304 else{throw URLError(.badServerResponse)}
            return (data,http)
        }
    }
    private func key(_ t:Song)->URL{
        folder.appendingPathComponent(Data(t.id.utf8).hexDigest+".json")
    }
    private func read(_ t:Song)->Entry?{
        guard let data=try? Data(contentsOf:key(t)) else{return nil}
        return try? JSONDecoder().decode(Entry.self,from:data)
    }
    private func save(_ value:Entry,_ t:Song)throws{
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        var url=folder
        var flags=URLResourceValues()
        flags.isExcludedFromBackup=true
        try? url.setResourceValues(flags)
        try JSONEncoder().encode(value).write(to:key(t),options:.atomic)
    }
    func text(_ song:Song)->String{
        if let local=song.lyrics,!local.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{return local}
        return read(song)?.text ?? ""
    }
    func note(_ song:Song)->String{
        if song.id==focus && !state.isEmpty{return state}
        if let date=read(song)?.retry,date>Date(){return "Aucune version fiable trouvée. Tu peux réessayer ou importer un fichier LRC."}
        return automatic ? "Aucune parole enregistrée pour ce morceau." : "Recherche automatique désactivée."
    }
    @Published var batch=""
    @Published var preparing=false
    private var batchTask:Task<Void,Never>?
    func stopBatch(){batchTask?.cancel();batchTask=nil;preparing=false;batch="Préparation arrêtée."}
    func prepare(_ items:[Song]){
        guard !preparing else{return}
        var seen=Set<String>()
        let list=items.filter{$0.file != nil && seen.insert($0.id).inserted}
        guard !list.isEmpty else{return}
        preparing=true
        batchTask=Task{
            var saved=0
            for (i,song) in list.enumerated(){
                if Task.isCancelled{return}
                batch="Paroles · \(i+1) / \(list.count)"
                while running && !Task.isCancelled{try? await Task.sleep(nanoseconds:200000000)}
                if Task.isCancelled{return}
                if text(song).isEmpty && (read(song)?.retry ?? Date.distantPast)<Date(){
                    if prefs.double(forKey:"lrclibRetry41")>Date().timeIntervalSince1970{break}
                    enqueue(song,manual:true)
                    while running && !Task.isCancelled{try? await Task.sleep(nanoseconds:200000000)}
                }
                if !text(song).isEmpty{saved+=1}
            }
            if Task.isCancelled{return}
            preparing=false;batch="Paroles disponibles · \(saved) sur \(list.count)"
        }
    }
    func clear(){
        stopBatch();batch=""
        generation+=1;queued=nil;inFlight="";focus="";state=""
        if FileManager.default.fileExists(atPath:folder.path){try? FileManager.default.removeItem(at:folder)}
        revision+=1
    }
    private static func clean(_ s:String)->String{
        s.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"fr_FR")).lowercased()
          .components(separatedBy:CharacterSet.alphanumerics.inverted).filter{!$0.isEmpty}.joined(separator:" ")
    }
    static func choose(_ candidates:[Match],_ song:Song)->String?{
        let title=clean(song.title),artist=clean(song.artist)
        guard !title.isEmpty else{return nil}
        var best="",score = -Double.infinity
        var artists=Set<String>()
        for x in candidates {
            let other=clean(x.artistName ?? "")
            guard clean(x.trackName ?? x.name ?? "")==title,x.instrumental != true else{continue}
            if !artist.isEmpty && other != artist{continue}
            let known=song.duration>0 && (x.duration ?? 0)>0
            let gap=known ? abs(song.duration-(x.duration ?? 0)):0
            if gap>7 || (artist.isEmpty && (!known || gap>2)){continue}
            let timed=(x.syncedLyrics ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            let sync=timed.range(of:#"\[\d{1,3}:[0-5]?\d"#,options:.regularExpression) != nil
            let raw=sync ? timed:(x.plainLyrics ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            if raw.isEmpty || raw.utf8.count>250000{continue}
            artists.insert(other)
            let rank=(sync ? 20.0:0.0)+(known ? 8.0-gap:0.0)
            if rank>score{best=raw;score=rank}
        }
        if artist.isEmpty && artists.count != 1{return nil}
        return best.isEmpty ? nil:best
    }
    func enqueue(_ t:Song,manual:Bool=false){
        guard manual || (automatic && t.file != nil) else{return}
        if !text(t).isEmpty{return}
        if !manual,let date=read(t)?.retry,date>Date(){return}
        guard !t.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
        if inFlight==t.id || queued?.0.id==t.id{return}
        queued=(t,manual)
        focus=t.id;state="Recherche sur LRCLIB…";revision+=1
        if !running {
            running=true
            Task{[weak self] in await self?.drain()}
        }
    }
    private func drain()async{
        defer{running=false;inFlight=""}
        while let (t,manual)=queued{
            queued=nil
            let current=generation
            inFlight=t.id
            let wait=lastRequest.addingTimeInterval(1.5).timeIntervalSinceNow
            if wait>0 {try? await Task.sleep(nanoseconds:UInt64(min(wait,2)*1e9))}
            guard generation==current,(manual || automatic),text(t).isEmpty else{continue}
            if prefs.double(forKey:"lrclibRetry41")>Date().timeIntervalSince1970 {
                update(t,"LRCLIB demande une pause. Réessaie plus tard.");continue
            }
            var url=URLComponents(string:"https://lrclib.net/api/search")!
            url.queryItems=[URLQueryItem(name:"track_name",value:String(t.title.prefix(240)))]
            if !t.artist.isEmpty{url.queryItems?.append(URLQueryItem(name:"artist_name",value:String(t.artist.prefix(200))))}
            url.percentEncodedQuery=url.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
            guard let link=url.url else{continue}
            var req=URLRequest(url:link,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:14)
            req.setValue("Auralis v5.1.0 (https://github.com/nicolas2638/auralis-ios)",forHTTPHeaderField:"User-Agent")
            req.setValue("application/json",forHTTPHeaderField:"Accept")
            do{
                let (data,response)=try await fetch(req)
                lastRequest=Date()
                if response.statusCode==429 || response.value(forHTTPHeaderField:"Retry-After") != nil{
                    let seconds=Double(response.value(forHTTPHeaderField:"Retry-After") ?? "") ?? 120
                    prefs.set(Date().timeIntervalSince1970+max(2,seconds)+Double.random(in:1...4),forKey:"lrclibRetry41")
                    if generation==current{update(t,"LRCLIB demande une pause. Réessaie plus tard.")}
                    continue
                }
                guard current==generation else{continue}
                guard response.statusCode==200 else{throw URLError(.badServerResponse)}
                let rows=try JSONDecoder().decode([Match].self,from:data)
                if let body=Self.choose(rows,t) {
                    try save(Entry(text:body,retry:nil),t)
                    update(t,"Paroles LRCLIB disponibles hors ligne.")
                }else{
                    try save(Entry(text:"",retry:Date().addingTimeInterval(86400)),t)
                    update(t,"Pas de correspondance sûre. Tu peux importer un LRC.")
                }
            }catch{
                lastRequest=Date()
                if generation==current{update(t,"Recherche ou enregistrement impossible. Réessaie avec Internet.")}
            }
        }
    }
    private func update(_ t:Song,_ value:String){
        if focus==t.id {state=value}
        revision+=1
    }
}

struct LyricsPreferences:View{
    @ObservedObject var words=OfflineLyrics.shared
    @State var clear=false
    var body:some View {
        Section{
            Toggle("Paroles automatiques",isOn:$words.automatic)
            Button("Effacer les paroles LRCLIB",role:.destructive){clear=true}
                .confirmationDialog("Effacer les paroles téléchargées sur cet iPhone ?",isPresented:$clear){
                    Button("Effacer",role:.destructive){words.clear()}
                }
        } header:{Text("Paroles hors ligne")} footer:{
            Text("Pour un titre local sans paroles, Auralis envoie son titre et l’artiste à LRCLIB. Les paroles trouvées restent sur cet iPhone. Les imports LRC sont prioritaires.")
        }
    }
}
