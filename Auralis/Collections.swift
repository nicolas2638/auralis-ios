import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

struct Playlists:View{
    @EnvironmentObject var lib:Library
    @AppStorage("hidden") var hidden=""
    @State var q=""
    @State var kind="Toutes"
    @State var name=""
    @State var create=false
    var rows:[Playlist]{
        lib.db.playlists.filter{p in
            (kind=="Toutes"||p.kind==kind) && (q.isEmpty||p.name.localizedStandardContains(q)) && !hidden.split(separator:"\n").contains(Substring(p.id))
        }
    }
    var body:some View{
        NavigationStack{
            List{
                Button{create=true;name=""}label:{Label("Créer une playlist",systemImage:"plus.circle.fill")}
                Picker("Filtre",selection:$kind){forKind("Toutes");forKind("Perso");forKind("Dossier");forKind("Lyra");forKind("Site")}.pickerStyle(.segmented)
                if rows.isEmpty {Text("Retrouve tes listes ici après l’import depuis Bibliothèque.").foregroundStyle(.secondary)}
                ForEach(rows){p in ListLink(p:p)}
            }.navigationTitle("Playlists").searchable(text:$q,prompt:"Filtrer les playlists")
            .alert("Nouvelle playlist",isPresented:$create){
                TextField("Nom",text:$name)
                Button("Créer"){lib.update(Playlist(name:name,trackIds:[]))}.disabled(name.trimmingCharacters(in:.whitespaces).isEmpty)
                Button("Annuler",role:.cancel){}
            }
        }
    }
    func forKind(_ name:String)->some View{Text(name).tag(name)}
}
struct ListLink:View{
    var p:Playlist
    var body:some View{
        NavigationLink{Detail(initial:p)}label:{
            HStack(spacing:12){
                Image(systemName:p.id.hasPrefix("mix/") ? "sparkles":p.kind=="Dossier" ? "folder.fill":"music.note.list").font(.title2).foregroundStyle(mint).frame(width:46,height:46).background(mint.opacity(0.1),in:RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:4){
                    Text(p.name).lineLimit(2).fontWeight(.semibold)
                    Text("\(p.kind) · \(p.trackIds.count) titres").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.vertical,3)
        }
    }
}
struct Detail:View{
    @EnvironmentObject var lib:Library
    @Environment(\.dismiss) var dismiss
    var initial:Playlist
    @State var name=""
    @State var q=""
    @State var naming=false
    @State var deleting=false
    @State var adding=false
    @AppStorage("hidden") var hidden=""
    var p:Playlist{lib.db.playlists.first{$0.id==initial.id} ?? initial}
    var isMix:Bool{initial.id.hasPrefix("mix/")}
    var editable:Bool{!isMix && q.isEmpty}
    var body:some View{
        let rows=lib.songs(p).filter{$0.matches(q)}
        List {
            Section{
                if let info=p.detail{Text(info).font(.subheadline)}
                Text("\(rows.filter{$0.file != nil}.count) sur \(rows.count) hors ligne").font(.caption).foregroundStyle(.secondary)
                StartButtons(items:rows)
                PrepareLyrics(items:rows)
                if isMix{Button("Enregistrer dans mes playlists"){name=p.name;naming=true}}
                else{Button{adding=true}label:{Label("Ajouter des titres",systemImage:"plus")}}
            }
            Section{
                ForEach(rows.indices,id:\.self){i in SongRow(t:rows[i],items:rows)}
                    .onDelete(perform:editable ? remove:nil).onMove(perform:editable ? move:nil)
            }
        }.navigationTitle(p.name).searchable(text:$q,prompt:"Dans cette playlist")
        .toolbar{
            if editable {EditButton()}
            Menu{
                if !isMix{Button("Renommer"){name=p.name;naming=true}}
                Button("Masquer"){hidden+="\n"+p.id;dismiss()}
                if !isMix{Button("Supprimer",role:.destructive){deleting=true}}
            }label:{Image(systemName:"ellipsis.circle")}
        }
        .sheet(isPresented:$adding){AddSongs(initial:p)}
        .alert(isMix ? "Enregistrer le mix":"Renommer",isPresented:$naming){
            TextField("Nom",text:$name)
            Button("Enregistrer"){
                if isMix {lib.update(Playlist(name:name,trackIds:p.trackIds))}
                else {var copy=p;copy.name=name;lib.update(copy)}
            }.disabled(name.trimmingCharacters(in:.whitespaces).isEmpty)
            Button("Annuler",role:.cancel){}
        }
        .confirmationDialog("Supprimer cette playlist ? Les MP3 resteront sur l’iPhone.",isPresented:$deleting,titleVisibility:.visible){
            Button("Supprimer la playlist",role:.destructive){lib.db.playlists.removeAll{$0.id==initial.id};lib.save();dismiss()}
        }
    }
    func remove(_ set:IndexSet){var copy=p;copy.trackIds.remove(atOffsets:set);lib.update(copy)}
    func move(_ set:IndexSet,_ to:Int){var copy=p;copy.trackIds.move(fromOffsets:set,toOffset:to);lib.update(copy)}
}
struct AddSongs:View{
    @EnvironmentObject var lib:Library
    @Environment(\.dismiss) var dismiss
    var initial:Playlist
    @State var q=""
    @State var ids=[String]()
    var body:some View{
        NavigationStack{
            List(lib.db.tracks.filter{$0.matches(q)}){song in
                Button{
                    if ids.contains(song.id){ids.removeAll{$0==song.id}}
                    else{ids.append(song.id)}
                }label:{
                    HStack{Image(systemName:initial.trackIds.contains(song.id)||ids.contains(song.id) ? "checkmark.circle.fill":"circle")
                        Text(song.display);Spacer();Text(song.artist).font(.caption).foregroundStyle(.secondary)}
                }.disabled(initial.trackIds.contains(song.id))
            }.navigationTitle("Ajouter des titres").searchable(text:$q)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("Annuler"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Ajouter (\(ids.count))"){var copy=initial;copy.trackIds+=ids;lib.update(copy);dismiss()}}
            }
        }
    }
}
struct Artists:View{
    @EnvironmentObject var lib:Library
    @State var albums=false
    @State var q=""
    var body:some View{
        let groups=Dictionary(grouping:lib.available){t in albums ? t.album:t.artist}
        List{
            Picker("Parcourir",selection:$albums){Text("Artistes").tag(false);Text("Albums").tag(true)}.pickerStyle(.segmented)
            ForEach(groups.keys.sorted().filter{q.isEmpty || $0.localizedStandardContains(q)},id:\.self){key in
                let songs=groups[key] ?? []
                let title=key.isEmpty ? "Non renseigné":key
                NavigationLink{
                    List{StartButtons(items:songs);SongRows(items:songs)}.navigationTitle(title)
                }label:{HStack{Text(title);Spacer();Text("\(songs.count)").foregroundStyle(.secondary)}}
            }
        }.navigationTitle("Mes MP3").searchable(text:$q)
    }
}
struct History:View{
    @EnvironmentObject var lib:Library
    var body:some View {
        let songs=lib.player.recent.compactMap{lib.song($0)}
        List{if songs.isEmpty{Text("Ton historique s’affichera ici.")}else{StartButtons(items:songs);SongRows(items:songs)}}.navigationTitle("Écoutes récentes")
    }
}
struct ForYou:View{
    @EnvironmentObject var lib:Library
    @State var q=""
    @State var name=""
    @State var note=""
    @State var ids=[String]()
    @State var saving=false
    @State var pending=false
    @State var model=0
    @AppStorage("hidden") var hidden=""
    var body:some View{
        NavigationStack{
            List{
                Section{
                    TextField("Ex. 15 titres de rap français",text:$q,axis:.vertical).lineLimit(1...4).disabled(pending)
                    ScrollView(.horizontal,showsIndicators:false){
                        HStack{
                            ForEach(["Musica italiana anni 90","Mes favoris","Pour faire du sport","Piano per studiare"],id:\.self){s in
                                Button(s){q=s}.font(.caption).buttonStyle(.bordered).disabled(pending)
                            }
                        }
                    }
                    Picker("Assistant",selection:$model){
                        Text("Sur l’iPhone").tag(0)
                        if lib.pc != nil{Text("Ollama sur mon PC").tag(1)}
                        Text("Mots-clés hors ligne").tag(2)
                    }.disabled(pending)
                    Button{generate()}label:{
                        HStack{if pending{ProgressView()}else{Image(systemName:"sparkles")};Text(pending ? "Sélection en cours…":"Créer avec mes MP3").bold()}
                    }.disabled(pending||q.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty||lib.available.isEmpty)
                    if !note.isEmpty{Text(note).font(.caption).foregroundStyle(.secondary)}
                }header:{Text("Ta playlist · Français ou italien")}footer:{
                    if lib.available.isEmpty{Text("Ajoute d’abord des MP3 dans Bibliothèque.")}
                    else{Text(model==1 ? "Seule ta demande est transmise à Ollama sur le PC associé.":"L’IA Apple est utilisée si elle est disponible. La recherche par mots-clés fonctionne aussi hors ligne.")}
                }
                let results=ids.compactMap{lib.song($0)}
                if !results.isEmpty{
                    Section("Ta sélection"){
                        StartButtons(items:results)
                        Button("Enregistrer la playlist"){name=String(q.prefix(80));saving=true}
                        SongRows(items:results)
                    }
                }
                NavigationLink("Écoutes récentes"){History()}
                let mixes=lib.mixes.filter{!hidden.split(separator:"\n").contains(Substring($0.id))}
                if !mixes.isEmpty{Section("Mixes de la bibliothèque"){ForEach(mixes){m in ListLink(p:m)}}}
            }.navigationTitle("Pour toi").scrollDismissesKeyboard(.interactively)
            .alert("Enregistrer la playlist",isPresented:$saving){
                TextField("Nom",text:$name)
                Button("Enregistrer"){lib.update(Playlist(name:name,trackIds:ids));note="Enregistrée dans Playlists."}.disabled(name.isEmpty)
                Button("Annuler",role:.cancel){}
            }
        }
    }
    func generate(){
        pending=true;note="";ids=[]
        Task{
            defer{pending=false}
            var hints=""
            if model==1,let pc=lib.pc{
                hints=(try? await pc.ask(q)) ?? ""
            }else if model==0{
                #if canImport(FoundationModels)
                if #available(iOS 26.0,*),SystemLanguageModel.default.isAvailable{
                    let assistant=LanguageModelSession(instructions:"Analyse la demande musicale française ou italienne. Donne seulement 15 noms d’artistes, genres ou mots-clés pour une recherche locale. Respecte les exclusions.")
                    hints=(try? await assistant.respond(to:q).content) ?? ""
                }
                #endif
            }
            ids=lib.selection(q,hints:hints).map{$0.id}
            let mode=hints.isEmpty ? "Mots-clés hors ligne":model==1 ? "Ollama":"IA sur l’iPhone"
            note=mode+" · "+(ids.isEmpty ? "Aucun titre trouvé. Essaie un artiste présent sur l’iPhone.":"\(ids.count) titres")
        }
    }
}
