import SwiftUI
import UniformTypeIdentifiers

let mint=Color(red:0.36,green:0.94,blue:0.76)
let ink=Color(red:0.05,green:0.05,blue:0.065)
@main struct AuralisApp:App{
    @StateObject private var library=Library.shared
    var body:some Scene{
        WindowGroup{
            RootView().modifier(AuralisTint()).environmentObject(library).environmentObject(library.player)
                .preferredColorScheme(.dark)
        }
    }
}
struct RootView:View {
    @EnvironmentObject var lib:Library
    @StateObject private var lyra=LyraSession()
    @Environment(\.scenePhase) private var phase
    var body:some View {
        VStack(spacing:0){
            ZStack{
                // Retain a single player while navigating, including its browsing history.
                if lyra.webView != nil {
                    LyraPanel()
                        .allowsHitTesting(lyra.tab==4)
                        .accessibilityHidden(lyra.tab != 4)
                }
                if lyra.tab != 4 {
                    Group{
                        switch lyra.tab {
                        case 1:Playlists()
                        case 2:ForYou()
                        case 3:Explore()
                        default:Home()
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity).background(ink)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            if lib.busy{
                HStack{ProgressView();Text(lib.status).font(.footnote).lineLimit(1);Spacer()
                    Button("Arrêter"){lib.stop=true}.font(.footnote)
                }.padding(10)
            }
            if lyra.ownsAudio {
                if lyra.tab != 4 || lyra.imports { LyraBar() }
            } else if lyra.tab != 4 || lyra.imports {
                MiniPlayer()
            }
            Divider()
            HStack(spacing:0){
                tabButton(0,"Mes titres","music.note.house.fill")
                tabButton(1,"Playlists","music.note.list")
                tabButton(2,"Pour toi","sparkles")
                tabButton(3,"Explorer","magnifyingglass")
                tabButton(4,"Lyra",lyra.playing ? "waveform":"waveform.circle")
            }.padding(.top,7).padding(.bottom,5)
        }.background(ink.ignoresSafeArea())
        .environmentObject(lyra)
        .onAppear{lyra.attach(lib.player)}
        .onChange(of:phase){newPhase in
            if newPhase != .background {lyra.refreshPlayback()}else{lib.player.checkpoint()}
        }
        .task(id:lyra.webView != nil && phase == .active) {
            guard phase == .active,lyra.webView != nil else{return}
            while !Task.isCancelled {
                lyra.refreshPlayback()
                do{try await Task.sleep(nanoseconds:lyra.tab==4 ? 400_000_000:900_000_000)}catch{return}
            }
        }
        .alert("Auralis",isPresented:Binding(get:{lib.notice != nil},set:{if !$0{lib.notice=nil}})){
            Button("OK"){lib.notice=nil}
        }message:{Text(lib.notice ?? "")}
    }
    func tabButton(_ i:Int,_ name:String,_ symbol:String)->some View {
        Button{lyra.select(i)}label:{
            VStack(spacing:4){Image(systemName:symbol).font(.title3);Text(name).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.82)}
                .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle()).foregroundStyle(lyra.tab==i ? mint:Color.gray)
        }
    }
}
enum ImportMode {case music,directory,backup}
struct Home:View{
    @EnvironmentObject var lib:Library
    @State var mode:ImportMode = .music
    @State var importing=false
    @State var q=""
    @State var filter=0
    @State var sort=0
    var types:[UTType]{switch mode{case .music:return [.audio,.mp3,.mpeg4Audio];case .directory:return [.folder];case .backup:return [.data]}}
    var rows:[Song]{
        let base:[Song]
        switch filter{
        case 1:base=lib.available
        case 2:base=lib.db.tracks.filter{$0.favorite}
        case 3:base=lib.db.tracks.filter{!$0.playable}
        default:base=lib.db.tracks
        }
        let items=base.filter{$0.matches(q)}
        if sort==2{return Array(items.reversed())}
        return items.sorted{(sort==0 ? $0.display:$0.artist+$0.display).localizedStandardCompare(sort==0 ? $1.display:$1.artist+$1.display) == .orderedAscending}
    }
    func pick(_ type:ImportMode){mode=type;importing=true}
    var body:some View {
        NavigationStack{
            List{
                Section{
                    HStack{
                        Image(systemName:"waveform").font(.title2.bold()).foregroundStyle(mint)
                        VStack(alignment:.leading,spacing:4){
                            Text("\(lib.available.count) titres hors ligne").font(.headline)
                            Text("\(lib.db.playlists.count) playlists · sur cet iPhone").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        NavigationLink(destination:Preferences()){Image(systemName:"slider.horizontal.3")}.fixedSize().accessibilityLabel("Réglages")
                    }.padding(.vertical,4)
                }.listRowBackground(mint.opacity(0.10))
                Section{
                    StudioButton()
                    Menu{
                        Button("Fichiers audio"){pick(.music)}
                        Button("Dossier et sous-dossiers"){pick(.directory)}
                    }label:{Label("Ajouter de la musique",systemImage:"plus.circle.fill")}
                    NavigationLink{PCView()}label:{Label("Depuis mon PC",systemImage:"desktopcomputer")}
                    Button{pick(.backup)}label:{Label("Importer mes listes du site ou Lyra",systemImage:"square.and.arrow.down")}
                }footer:{
                    if lib.db.tracks.isEmpty{Text("Sélectionne les deux fichiers JSON du site, puis ajoute tes MP3. Les listes et la musique restent sur ton iPhone.")}
                }.disabled(lib.busy)
                if !lib.db.tracks.isEmpty {
                    Section{
                        Picker("Titres",selection:$filter){
                            Text("Tous").tag(0);Text("Hors ligne").tag(1);Text("Favoris").tag(2);Text("À relier").tag(3)
                        }.pickerStyle(.segmented)
                        let items=rows
                        if !items.isEmpty{
                            HStack{
                                StartButtons(items:items)
                                Spacer()
                                Menu{
                                    Picker("Tri",selection:$sort){Text("Titre").tag(0);Text("Artiste").tag(1);Text("Ajouts récents").tag(2)}
                                }label:{Image(systemName:"arrow.up.arrow.down").padding(8)}.accessibilityLabel("Trier")
                            }.buttonStyle(.borderless)
                            SongRows(items:items)
                        }else{Text("Aucun titre dans cette sélection.").foregroundStyle(.secondary)}
                    }
                }
            }.navigationTitle("Auralis").scrollContentBackground(.hidden).background(ink)
            .searchable(text:$q,prompt:"Titre, artiste ou album")
            .fileImporter(isPresented:$importing,allowedContentTypes:types,allowsMultipleSelection:mode != .directory){result in
                switch result {
                case .success(let urls):lib.loadFiles(urls)
                case .failure(let e):lib.notice=e.localizedDescription
                }
            }
        }
    }
}
struct Preferences:View{
    @EnvironmentObject var lib:Library
    @AppStorage("seconds") var seconds=10.0
    @AppStorage("hidden") var hidden=""
    var body:some View{
        Form{
            Section{
                MixSwitch()
                HStack{Text("Fondu maximal");Spacer();Text("\(Int(seconds)) s").monospacedDigit()}
                Slider(value:$seconds,in:2...10,step:1)
            }footer:{Text("Entre deux fichiers locaux, Automix adapte le fondu à la durée des titres et au tempo lorsqu’il est détecté.")}
            LyricsPreferences()
            Section("Bibliothèque"){
                Button("Réafficher les playlists et mixes masqués"){hidden=""}.disabled(hidden.isEmpty)
                NavigationLink("Artistes et albums"){Artists()}
                NavigationLink("Écoutes récentes"){History()}
                if let url=Self.exportURLFrom(lib){
                    ShareLink(item:url){Label("Exporter mes listes et favoris",systemImage:"square.and.arrow.up")}
                }
            }
            Section{Text("Auralis 4.1 · iPhone").font(.headline)
                Text("Tes MP3 restent en local. L’export des listes ne contient pas les fichiers audio. Lyra se connecte à son site quand tu ouvres son onglet. Tes listes locales restent sur cet iPhone.").font(.footnote)
            }
        }.navigationTitle("Réglages")
    }
    @MainActor static func exportURLFrom(_ lib:Library)->URL?{
        struct Export:Encodable {var auralisVersion=3;let playlists:[Playlist];let tracks:[Song];let automix:Bool}
        let tracks=lib.db.tracks.map{t -> Song in
            var copy=t;copy.file=nil;copy.cover=nil;copy.lyrics=nil;copy.group=nil;copy.aliases=[];copy.media=nil
            return copy
        }
        guard let data=try? JSONEncoder().encode(Export(playlists:lib.db.playlists,tracks:tracks,automix:lib.db.automix)) else{return nil}
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("Auralis-listes.json")
        do{try data.write(to:url,options:.atomic);return url}catch{return nil}
    }
}
struct MixSwitch:View{
    @EnvironmentObject var lib:Library
    var body:some View{Toggle("Automix",isOn:Binding(get:{lib.db.automix},set:{lib.db.automix=$0;lib.player.automix=$0;lib.save(false)}))}
}
struct Art:View{
    let t:Song
    var size:CGFloat=44
    var body:some View{
        Group{
            if let cover=t.cover,let art=UIImage(contentsOfFile:Library.storage.appendingPathComponent(cover).path){
                Image(uiImage:art).resizable().scaledToFill()
            }else{
                ZStack{
                    LinearGradient(colors:[mint.opacity(0.38),Color.indigo.opacity(0.34),Color.black],startPoint:.topLeading,endPoint:.bottomTrailing)
                    Image(systemName:t.file != nil ? "music.note":t.stream != nil ? "globe":"link").font(.system(size:size*0.42,weight:.medium)).foregroundStyle(mint)
                }
            }
        }.frame(width:size,height:size).clipShape(RoundedRectangle(cornerRadius:min(22,size/4)))
    }
}
struct StartButtons:View{
    @EnvironmentObject var lib:Library
    var items:[Song]
    var body:some View{
        HStack(spacing:18){
            Button{lib.player.play(items)}label:{Label("Écouter",systemImage:"play.fill")}
            Button{lib.player.play(items,shuffle:true)}label:{Label("Aléatoire",systemImage:"shuffle")}
        }.font(.subheadline.bold()).buttonStyle(.borderless).disabled(!items.contains{$0.playable})
    }
}
struct SongRows:View{
    var items:[Song]
    var body:some View {
        ForEach(items.indices,id:\.self){i in SongRow(t:items[i],items:items)}
    }
}
struct SongRow:View{
    @EnvironmentObject var lyra:LyraSession
    @EnvironmentObject var lib:Library
    @Environment(\.openURL) var open
    var t:Song
    var items:[Song]
    @State var relink=false
    @State var creating=false
    @State var name=""
    var body:some View{
        HStack(spacing:10){
            Button{
                if t.playable{lib.player.play(items,from:t)}
                else if let url=URL(string:t.link ?? ""),url.scheme=="https"{open(url)}
                else{relink=true}
            }label:{
                HStack(spacing:11){
                    Art(t:t)
                    VStack(alignment:.leading,spacing:3){
                        Text(t.display).font(.body.weight(.medium)).lineLimit(1)
                        Text([t.artist,t.file != nil ? "" : t.stream != nil ? "En ligne":(t.link ?? "").isEmpty ? "Associer un MP3":"Ouvrir en ligne"].filter{!$0.isEmpty}.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength:0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button{lib.heart(t)}label:{Image(systemName:(lib.song(t.id) ?? t).favorite ? "heart.fill":"heart").frame(width:32,height:42)}.accessibilityLabel("Favori").buttonStyle(.borderless)
            Menu{
                if t.playable{
                    Button("Écouter ensuite"){lib.player.append(t,first:true)}
                    Button("Ajouter à la file"){lib.player.append(t)}
                }
                Menu("Ajouter à une playlist"){
                    Button("Nouvelle playlist"){name="";creating=true}
                    ForEach(lib.db.playlists){p in Button(p.name){lib.attach(t,to:p)}}
                }
                if !t.title.isEmpty {
                    Button("Copier le titre et afficher Lyra"){lyra.copyForSearch(t)}
                }
                if t.download != nil {Button("Garder hors ligne"){lib.download(t)}.disabled(lib.busy)}
                if let license=t.licenseLink,let url=URL(string:license){Link("Licence · "+t.album,destination:url)}
                if t.file==nil {Button("Associer un MP3"){lib.remember(t);relink=true}}
                if let url=URL(string:t.link ?? ""),url.scheme=="https"{Link("Ouvrir la source",destination:url)}
                if let url=t.localURL{ShareLink(item:url){Text("Partager le fichier")}}
                Text(t.subtitle)
            }label:{Image(systemName:"ellipsis").frame(width:30,height:42)}.accessibilityLabel("Options du titre")
        }.padding(.vertical,2)
        .alert("Nouvelle playlist",isPresented:$creating){
            TextField("Nom",text:$name)
            Button("Créer"){lib.remember(t);lib.update(Playlist(name:name,trackIds:[t.id]))}.disabled(name.trimmingCharacters(in:.whitespaces).isEmpty)
            Button("Annuler",role:.cancel){}
        }
        .sheet(isPresented:$relink){MatchFile(missing:t)}
    }
}
struct MatchFile:View{
    @EnvironmentObject var lib:Library
    @Environment(\.dismiss) var dismiss
    var missing:Song
    @State var q=""
    var body:some View{
        NavigationStack{
            List{
                Section{Text(missing.display).font(.headline);Text("Choisis le fichier correspondant. Ce choix s’applique à toutes tes playlists.").font(.footnote)}
                if lib.available.isEmpty{Text("Ajoute d’abord tes MP3 dans Bibliothèque.")}
                ForEach(lib.available.filter{$0.matches(q)}){t in
                    Button{lib.replace(missing,with:t);dismiss()}label:{VStack(alignment:.leading){Text(t.display);Text(t.subtitle).font(.caption)}}
                }
            }.navigationTitle("Associer un MP3").searchable(text:$q).toolbar{Button("Fermer"){dismiss()}}
        }
    }
}
