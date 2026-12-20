import SwiftUI

struct Playlists:View{
    @EnvironmentObject var lib:Library
    @AppStorage("hidden") var hidden=""
    @State var q=""
    @State var kind="Toutes"
    @EnvironmentObject var lyra: LyraSession
    @State var create=false
    var rows:[Playlist]{
        lib.db.playlists.filter{p in
            (kind=="Toutes"||p.kind==kind) && (q.isEmpty||p.name.localizedStandardContains(q)) && !hidden.split(separator:"\n").contains(Substring(p.id))
        }
    }
    var body:some View{
        NavigationStack{
            List{
                Section {
                    Button { lyra.select(2) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Label("Créer avec mes MP3", systemImage: "sparkles").font(.headline)
                            Text("Décris ton envie, puis ajuste la sélection.").font(.footnote).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    }.listRowBackground(mint.opacity(0.10))
                    Button { create = true } label: { Label("Choisir les titres moi-même", systemImage: "plus.circle.fill") }
                }
                Picker("Filtre",selection:$kind){forKind("Toutes");forKind("Perso");forKind("Dossier");forKind("Lyra");forKind("Site")}.pickerStyle(.segmented)
                if rows.isEmpty {Text("Aucune playlist ici. Crée ta première liste ou change le filtre.").foregroundStyle(.secondary)}
                ForEach(rows){p in ListLink(p:p)}
            }.navigationTitle("Playlists").searchable(text:$q,prompt:"Filtrer les playlists")
            .sheet(isPresented: $create) {
                TrackPicker(existing: [], creating: true) { _ in q = ""; kind = "Toutes" }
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
        .sheet(isPresented: $adding) {
            TrackPicker(existing: p.trackIds) { ids in
                var copy = p
                var used = Set(copy.trackIds)
                copy.trackIds += ids.filter { used.insert($0).inserted }
                lib.update(copy)
            }
        }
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
struct TrackPicker: View {
    @EnvironmentObject var lib: Library
    @Environment(\.dismiss) private var dismiss
    var existing: [String]
    var localOnly = false
    var creating = false
    var completion: ([String]) -> Void = { _ in }
    @State private var name = ""
    @State private var query = ""
    @State private var filter = 0
    @State private var ordered: [String] = []
    @State private var selected = Set<String>()
    @State private var failed = false
    private var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var visible: [Song] {
        lib.db.tracks.filter { song in
            (!localOnly || song.file != nil) && (filter != 1 || song.favorite)
                && (filter != 2 || song.file != nil) && song.matches(query)
        }
    }

    var body: some View {
        let rows = visible
        let blocked = Set(existing)
        let allowed = rows.filter { !blocked.contains($0.id) && !selected.contains($0.id) }
        return NavigationStack {
            List {
                if creating {
                    Section {
                        TextField("Nom de la playlist", text: $name)
                    } footer: {
                        Text(ordered.isEmpty ? "Sélectionne les morceaux à ajouter ou crée une liste vide." : "\(ordered.count) titres sélectionnés")
                    }
                }
                Section {
                    Picker("Afficher", selection: $filter) {
                        Text("Tous").tag(0)
                        Text("Favoris").tag(1)
                        if !localOnly { Text("Hors ligne").tag(2) }
                    }.pickerStyle(.segmented)
                    HStack {
                        Button("Tout sélectionner (\(allowed.count))") {
                            for song in allowed where selected.insert(song.id).inserted { ordered.append(song.id) }
                        }.disabled(allowed.isEmpty)
                        Spacer()
                        Button("Vider") { ordered.removeAll(); selected.removeAll() }.disabled(ordered.isEmpty)
                    }.font(.subheadline).buttonStyle(.borderless)
                }
                if rows.isEmpty { Text("Aucun titre dans cette sélection.").foregroundStyle(.secondary) }
                ForEach(rows) { song in
                    let added = blocked.contains(song.id)
                    let checked = added || selected.contains(song.id)
                    Button {
                        if selected.remove(song.id) != nil { ordered.removeAll { $0 == song.id } }
                        else { selected.insert(song.id); ordered.append(song.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                .font(.title3).foregroundStyle(checked ? mint : Color.gray)
                            Art(t: song, size: 38)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(song.display).foregroundStyle(.primary).lineLimit(1)
                                Text(added ? "Déjà dans la liste" : [song.artist, song.file == nil ? "En ligne ou à relier" : clock(song.duration)].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(added)
                        .accessibilityValue(checked ? "Sélectionné" : "Non sélectionné")
                }
            }
            .navigationTitle(creating ? "Nouvelle playlist" : "Ajouter des titres")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Titre, album ou artiste")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button((creating ? "Créer" : "Ajouter") + " (\(ordered.count))") {
                        if creating {
                            guard lib.insertNew(Playlist(name: title, trackIds: ordered)) else { failed = true; return }
                        }
                        completion(ordered)
                        dismiss()
                    }.disabled(creating ? title.isEmpty : ordered.isEmpty)
                }
            }
            .alert("Enregistrement impossible", isPresented: $failed) {
                Button("OK") { lib.notice = nil }
            } message: { Text(lib.notice ?? "Vérifie l’espace libre sur ton iPhone.") }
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
