import SwiftUI

enum Catalog {
    typealias Row=[String:Any]
    static let snapshot:[[String]]={
        guard let file=Bundle.main.url(forResource:"Catalog",withExtension:"json"),let data=try? Data(contentsOf:file) else{return []}
        return (try? JSONDecoder().decode([[String]].self,from:data)) ?? []
    }()
    static func url(_ endpoint:String,_ params:[String:String])->URL{
        var c=URLComponents(string:endpoint)!
        c.queryItems=params.map{URLQueryItem(name:$0.key,value:$0.value)}
        return c.url!
    }
    static func query(_ url:URL,key:String)async throws->[Row]{
        let (data,r)=try await URLSession.shared.data(for:URLRequest(url:url,timeoutInterval:14))
        guard (r as? HTTPURLResponse)?.statusCode==200,let obj=try JSONSerialization.jsonObject(with:data) as? Row,let rows=obj[key] as? [Row] else{throw Message("Catalogue temporairement indisponible.")}
        return rows
    }
    static func audius(_ path:String,q:String)async throws->[Row]{
        var args=["app_name":"Auralis","limit":"80"]
        if !q.isEmpty{args["query"]=q}
        return try await query(url("https://api.audius.co/v1/"+path,args),key:"data")
    }
    static func track(_ row:Row)->Song?{
        guard row["is_streamable"] as? Bool==true,row["is_available"] as? Bool==true,row["is_unlisted"] as? Bool==false,row["is_stream_gated"] as? Bool==false,(row["access"] as? Row)?["stream"] as? Bool==true,row["is_delete"] as? Bool != true,row["is_scheduled_release"] as? Bool != true,
              row["stream_conditions"] == nil || row["stream_conditions"] is NSNull, (row["allowed_api_keys"] as? [String] ?? []).isEmpty,
              let id=row["id"] as? String,let title=row["title"] as? String,let artist=(row["user"] as? Row)?["name"] as? String else{return nil}
        var t=Song(id:"audius:"+id,title:title,artist:artist,genre:row["genre"] as? String ?? "",duration:row["duration"] as? Double ?? 0)
        t.downloadAllowed=(row["is_downloadable"] as? Bool==true && (row["access"] as? Row)?["download"] as? Bool==true && row["is_download_gated"] as? Bool != true && (row["download_conditions"]==nil || row["download_conditions"] is NSNull))
        if let path=row["permalink"] as? String,path.hasPrefix("/"){t.link="https://audius.co"+path}
        return t.stream==nil ? nil:t
    }
    static func openMusic(_ q:String)async throws->[Song]{
        let rows=try await query(url("https://api.openverse.org/v1/audio/",["q":q,"source":"jamendo,wikimedia_audio","license":"cc0,by,by-sa,pdm","page_size":"30"]),key:"results")
        return rows.compactMap{row -> Song? in
            guard let title=row["title"] as? String,let artist=row["creator"] as? String,let source=row["foreign_landing_url"] as? String,let page=URLComponents(string:source),page.scheme=="https",
                  let license=row["license"] as? String,["cc0","pdm","by","by-sa"].contains(license),row["mature"] as? Bool==false,
                  let licenseURL=row["license_url"] as? String,URL(string:licenseURL)?.host=="creativecommons.org",licenseURL.hasPrefix("https://"),let media=row["url"] as? String,let file=URLComponents(string:media),file.scheme=="https" else{return nil}
            var t=Song(id:"",title:title,artist:artist,album:"CC "+license.uppercased(),duration:(row["duration"] as? Double ?? 0)/1000,link:source)
            t.licenseLink=licenseURL
            if page.host=="www.jamendo.com",file.host=="prod-1.storage.jamendo.com",let id=file.queryItems?.first(where:{$0.name=="trackid"})?.value,page.path.hasPrefix("/track/"+id){
                t.id="jamendo:jm-"+id
            }else if page.host=="commons.wikimedia.org",file.host=="upload.wikimedia.org",file.path.hasPrefix("/wikipedia/commons/"),let id=page.queryItems?.first(where:{$0.name=="curid"})?.value,Int(id) != nil{
                t.id="commons:wm-"+id;t.media=media;t.downloadAllowed=true
            }
            return t.stream==nil ? nil:t
        }
    }
    static func store(_ q:String)async throws->[Song]{
        let rows=try await query(url("https://itunes.apple.com/search",["term":q,"country":"BE","entity":"song","limit":"60"]),key:"results")
        return rows.compactMap{r -> Song? in
            guard let title=r["trackName"] as? String,let artist=r["artistName"] as? String,let link=r["trackViewUrl"] as? String,let id=r["trackId"] as? Int,URL(string:link)?.host=="music.apple.com" else{return nil}
            return Song(id:"apple:\(id)",title:title,artist:artist,album:r["collectionName"] as? String ?? "",link:link)
        }
    }
}
struct OnlineList:Identifiable{
    var id:String
    var name:String
}
private struct CatalogPreview:View {
    @State private var input = ""
    @State private var submitted = ""
    private let sample: [(title:String, artist:String, source:String)] = [
        ("Around the World", "Daft Punk", "Spotify"),
        ("One More Time", "Daft Punk", "Lyra"),
        ("Harder, Better, Faster, Stronger", "Daft Punk", "Spotify"),
        ("Instant Crush", "Daft Punk", "Lyra"),
        ("Midnight City", "M83", "Spotify"),
        ("Intro", "The xx", "Lyra")
    ]
    private var matches: [(title:String, artist:String, source:String)] {
        let terms = submitted.split(whereSeparator: { $0.isWhitespace })
        guard !terms.isEmpty else { return [] }
        return sample.filter { row in
            let text = row.title + " " + row.artist
            return terms.allSatisfy { text.range(of: String($0), options:[.caseInsensitive,.diacriticInsensitive]) != nil }
        }
    }
    private func search() { submitted = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)) }
    var body: some View {
        List {
            Section {
                TextField("Titre ou artiste",text:$input).submitLabel(.search).onSubmit { search() }
                Button("Rechercher") { search() }
            } footer: {
                Text("Démo : exemples, pas de requête à Spotify ou Lyra. Essaie Daft Punk.")
            }
            if !submitted.isEmpty {
                Section("Résultats de démo") {
                    if matches.isEmpty { Text("Aucun résultat dans les exemples.") }
                    ForEach(matches.indices,id:\.self) { i in
                        VStack(alignment:.leading,spacing:4) {
                            Text(matches[i].title)
                            Text(matches[i].artist + " · " + matches[i].source + " (exemple)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.navigationTitle("Rechercher un morceau")
    }
}
struct Explore:View{
    @EnvironmentObject var lib:Library
    @State var q=""
    @State var msg=""
    @State var provider=0
    @State var results=[Song]()
    @State var online=[OnlineList]()
    @State var loading=false
    var local:[[String]]{
        if q.isEmpty{return Catalog.snapshot.filter{$0.count==4}}
        return Catalog.snapshot.filter{$0.prefix(3).joined(separator:" ").localizedStandardContains(q)}
    }
    var body:some View{
        NavigationStack{
            List{
                NavigationLink("Recherche en ligne · Démo"){CatalogPreview()}
                NavigationLink("Artistes et albums de mes MP3"){Artists()}
                Section{
                    TextField("Titre, artiste ou album",text:$q).submitLabel(.search).onSubmit{if provider != 0{go()}}
                    Picker("Catalogue",selection:$provider){
                        Text("Catalogue du site").tag(0)
                        Text("Titres Audius").tag(1)
                        Text("Playlists Audius").tag(2)
                        Text("Jamendo et Wikimedia").tag(3)
                        Text("Apple Music").tag(4)
                    }.disabled(loading).onChange(of:provider){_ in results=[];online=[];msg=""}
                    if provider != 0{Button(loading ? "Recherche…":"Rechercher en ligne"){go()}.disabled(q.count<2||loading)}
                    if !msg.isEmpty{Text(msg).foregroundStyle(.secondary)}
                }footer:{Text(provider==0 ? "Références MusicBrainz et clips du site. Recherche Jul ou Stromae pour retrouver leurs titres et albums.":"Certains titres s’ouvrent chez leur fournisseur. Une connexion peut être demandée par ce service.")}
                if provider==0{snapshot}
                if !results.isEmpty{Section("Résultats"){if results.contains(where:{$0.playable}){StartButtons(items:results)};SongRows(items:results)}}
                ForEach(online){item in NavigationLink(item.name){OnlineDetail(item:item)}}
                if !q.isEmpty{links}
            }.navigationTitle("Explorer")
        }
    }
    var snapshot:some View{
        let rows=local
        return Section(q.isEmpty ? "Clips du site":"Catalogue · \(rows.count)"){
            ForEach(rows.indices,id:\.self){i in
                let r=rows[i]
                if r.count==4{
                    let t=Song(id:"youtube:"+r[3],title:r[0],artist:r[1],link:"https://www.youtube.com/watch?v="+r[3])
                    SongRow(t:t,items:[t])
                }else{
                    Button{q=r[1]+" "+r[0];provider=4}label:{
                        VStack(alignment:.leading){Text(r[0]);Text(r[1]+" · "+r[2]).font(.caption).foregroundStyle(.secondary)}
                    }
                }
            }
        }
    }
    var links:some View{
        Section("Rechercher aussi sur"){
            Link("YouTube",destination:Catalog.url("https://www.youtube.com/results",["search_query":q]))
            Link("SoundCloud",destination:Catalog.url("https://soundcloud.com/search",["q":q]))
            if let url=URL(string:"https://open.spotify.com/search")?.appendingPathComponent(q){Link("Spotify",destination:url)}
            if let url=URL(string:q),url.scheme=="https",let host=url.host,["open.spotify.com","www.youtube.com","youtu.be","soundcloud.com","music.apple.com"].contains(host){Link("Ouvrir le lien collé",destination:url)}
        }
    }
    func go(){
        guard !loading,q.count>1 else{return}
        loading=true;results=[];msg="";online=[]
        Task{
            defer{loading=false}
            do{
                switch provider{
                case 1:results=try await Catalog.audius("tracks/search",q:q).compactMap{Catalog.track($0)}
                case 2:
                    online=try await Catalog.audius("playlists/search",q:q).compactMap{r in
                        guard let id=r["id"] as? String,id.range(of:"^[A-Za-z0-9]{3,32}$",options:.regularExpression) != nil,let name=r["playlist_name"] as? String,r["is_private"] as? Bool==false,r["is_album"] as? Bool != true else{return nil}
                        return OnlineList(id:id,name:name)
                    }
                case 3:results=try await Catalog.openMusic(q)
                case 4:results=try await Catalog.store(q)
                default:break
                }
                if results.isEmpty && online.isEmpty{msg="Aucun résultat disponible."}
            }catch{msg=error.localizedDescription}
        }
    }
}
struct OnlineDetail:View {
    @EnvironmentObject var lib:Library
    var item:OnlineList
    @State var items=[Song]()
    @State var msg="Chargement…"
    var body:some View{
        List{
            if items.isEmpty{Text(msg)}
            else{
                StartButtons(items:items)
                Button("Enregistrer les références dans Playlists"){
                    for t in items where lib.index[t.id]==nil {lib.db.tracks.append(t);lib.index[t.id]=lib.db.tracks.count-1}
                    lib.update(Playlist(id:"audius/"+item.id,name:item.name,trackIds:items.map{$0.id}))
                }
                SongRows(items:items)
            }
        }.navigationTitle(item.name).task{
            do{items=try await Catalog.audius("playlists/"+item.id+"/tracks",q:"").compactMap{Catalog.track($0)};msg="Aucun titre disponible."}
            catch{msg=error.localizedDescription}
        }
    }
}

extension Library {
    func download(_ t:Song){
        guard let url=t.download,!busy else{return}
        status="Téléchargement de "+t.display;stop=false
        Task{
            defer {status="";refresh()}
            do{
                let (file,response)=try await URLSession.shared.download(from:url)
                defer{try? FileManager.default.removeItem(at:file)}
                guard !stop else{return}
                guard (response as? HTTPURLResponse)?.statusCode==200,response.url?.scheme=="https",
                      let size=try file.resourceValues(forKeys:[.fileSizeKey]).fileSize,size>100,size<200*1024*1024 else{throw Message("Fichier indisponible ou trop volumineux.")}
                let formats=["audio/mpeg":"mp3","audio/mp4":"m4a","audio/flac":"flac","audio/wav":"wav","audio/x-wav":"wav","audio/aac":"aac"]
                let ext=formats[response.mimeType ?? ""] ?? ((response.suggestedFilename ?? "") as NSString).pathExtension.lowercased()
                guard FileImport.formats.contains(ext) else{throw Message("Format non pris en charge sur cet iPhone.")}
                var local=try await Task.detached{
                    try FileImport.scan(file,name:"Audio."+ext,group:nil)
                }.value
                guard local.duration>0 else{throw Message("Le service n’a pas fourni d’audio lisible.")}
                local.title=t.title;local.artist=t.artist;local.album=t.album;local.genre=t.genre
                local.link=t.link;local.licenseLink=t.licenseLink
                let existing=song(t.id)
                local.favorite=existing?.favorite ?? t.favorite
                try merge([local])
                if let missing=song(t.id),missing.file==nil{replace(missing,with:local)}
                if let i=index[local.id],!db.tracks[i].aliases.contains(t.id){db.tracks[i].aliases.append(t.id);save(false)}
                notice=t.display+" est disponible hors ligne."
            }catch{notice=error.localizedDescription}
        }
    }
}
