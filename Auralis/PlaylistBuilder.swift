import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

struct MixRequest: Encodable {
    let db: CollectionDB
    let query: String
    let hints: String
    let limit: Int
    let analysis: [String:SoundPrint]
    let recent: [String]
    let favoritesOnly: Bool
    let avoidRecent: Bool
    let exclude: String
    let variety: Bool
    let skip: [String]
}

struct MixPlan: Decodable {
    let ids: [String]
    let alternates: [String]
    let count: Int
    let unknownTempo: Int
    let excluded: [String]
}

@MainActor final class PlaylistDraft: ObservableObject {
    @Published var prompt = ""
    @Published var exclude = ""
    @Published var count = 20
    @Published var favoritesOnly = false
    @Published var avoidRecent = false
    @Published var variety = true
    @Published var assistant = 0
    @Published var name = ""
    @Published var ids: [String] = []
    @Published var swaps: [String] = []
    @Published var note = ""
    @Published var pending = false
    @Published var saved: Playlist?
    @Published var needsTempo = false
    @Published var scanning = false
    @Published var progress = ""
    private var task: Task<Void, Never>?
    private var tempoTask: Task<Void, Never>?
    private var request = 0
    private var previousTitle = ""

    func cancel() {
        request += 1
        task?.cancel()
        task = nil
        pending = false
    }

    private func suggestions(_ text: String, on lib: Library) async -> String {
        guard !text.isEmpty else { return "" }
        if assistant == 2, let pc = lib.pc {
            return (try? await pc.ask(text)) ?? ""
        }
        #if canImport(FoundationModels)
        if assistant == 1 {
            if #available(iOS 26.0,*), SystemLanguageModel.default.isAvailable {
                let model = LanguageModelSession(instructions: "Propose uniquement des artistes et genres pertinents pour la demande musicale française ou italienne, séparés par des virgules. Respecte les exclusions. Aucune phrase.")
                return (try? await model.respond(to: text).content) ?? ""
            }
        }
        #endif
        return ""
    }

    func generate(_ lib: Library) {
        guard !pending, !lib.available.isEmpty else { return }
        cancel()
        pending = true
        saved = nil
        let key = request
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        note = ""
        task = Task {
            defer { if key == request { pending = false; task = nil } }
            let hints = await suggestions(text, on: lib)
            guard !Task.isCancelled, key == request else { return }
            // Strip artwork paths and lyrics from the local ranking snapshot.
            let songs = lib.available.map { song -> Song in
                var t = song
                t.file = "local"; t.cover = nil; t.lyrics = nil; t.aliases = []; t.link = nil; t.media = nil
                return t
            }
            let db = CollectionDB(tracks: songs, playlists: lib.db.playlists)
            let input = MixRequest(db: db, query: text, hints: String(hints.prefix(1500)),
                                   limit: count, analysis: lib.player.log.analysis, recent: lib.player.recent,
                                   favoritesOnly: favoritesOnly, avoidRecent: avoidRecent,
                                   exclude: exclude, variety: variety, skip: [])
            do {
                let plan = try await Task.detached(priority: .userInitiated) { () throws -> MixPlan in
                    try Rules().call("playlistPlan", input)
                }.value
                guard !Task.isCancelled, key == request else { return }
                let mode = hints.isEmpty ? "Local" : (assistant == 2 ? "Ollama" : "IA de l’iPhone")
                var summary = [mode]
                if plan.ids.isEmpty {
                    summary.append("Aucun MP3 trouvé. Essaie moins de filtres ou vérifie les infos des titres.")
                } else if plan.ids.count < plan.count {
                    summary.append("\(plan.ids.count) sur \(plan.count) correspondent. Tu peux compléter à la main.")
                } else {
                    summary.append("\(plan.ids.count) titres trouvés")
                }
                if !plan.excluded.isEmpty { summary.append("Exclus " + plan.excluded.joined(separator: ", ")) }
                needsTempo = plan.unknownTempo > 0 && plan.ids.count < plan.count
                if needsTempo { summary.append("Tempo inconnu pour \(plan.unknownTempo) titres.") }
                if assistant != 0 && hints.isEmpty && !text.isEmpty { summary.append("Assistant indisponible, sélection locale.") }
                note = summary.joined(separator: " · ")
                ids = plan.ids.filter { lib.song($0)?.file != nil }
                swaps = plan.alternates
                if name.isEmpty || name == previousTitle {
                    name = text.isEmpty ? (favoritesOnly ? "Mes favoris" : "Mon mix") : String(text.prefix(72))
                    previousTitle = name
                }
            } catch {
                if key == request { note = "Sélection impossible. Ton aperçu précédent reste disponible." }
            }
        }
    }

    func replace(_ id: String) {
        guard let i = ids.firstIndex(of: id), let next = swaps.first(where: { !ids.contains($0) }) else { return }
        swaps.removeAll { $0 == next }
        ids[i] = next
    }

    func analyzeTempos(_ lib: Library) {
        if scanning { tempoTask?.cancel(); return }
        let missing = lib.available.filter { $0.bpm <= 0 && lib.player.log.analysis[$0.id] == nil }
        guard !missing.isEmpty else {
            needsTempo = false
            progress = "Tous les fichiers ont déjà été analysés."
            return
        }
        scanning = true
        tempoTask = Task {
            var found = 0
            defer {
                lib.player.log.save()
                scanning = false
                if !Task.isCancelled { needsTempo = false }
                tempoTask = nil
                progress = (Task.isCancelled ? "Analyse arrêtée" : "Analyse terminée") + " · \(found) tempos détectés"
            }
            for (i,song) in missing.enumerated() {
                guard !Task.isCancelled, let url = song.localURL else { break }
                progress = "\(i + 1) sur \(missing.count) · \(found) tempos détectés"
                let result = await Task.detached(priority: .utility) { SoundPrint.scan(url) }.value
                if let result {
                    lib.player.log.analysis[song.id] = result
                    if result.bpm > 0 { found += 1 }
                    if i % 20 == 19 { lib.player.log.save() }
                }
            }
        }
    }
}

struct ForYou: View {
    @EnvironmentObject var lib: Library
    @EnvironmentObject var draft: PlaylistDraft
    @EnvironmentObject var lyra: LyraSession
    @AppStorage("hidden") var hidden = ""
    @State private var advanced = false
    @State private var picking = false
    @State private var confirming = false
    @FocusState private var typing: Bool
    private var results: [Song] { draft.ids.compactMap { lib.song($0) } }
    private var mixes: [Playlist] {
        lib.mixes.filter { !hidden.split(separator: "\n").contains(Substring($0.id)) }
    }

    var body: some View {
        NavigationStack {
            List {
                if lib.available.isEmpty {
                    Section {
                        Label("Commence par ajouter tes MP3", systemImage: "music.note")
                        Button("Ouvrir Mes titres") { lyra.select(0) }
                    }
                } else {
                    requestSection
                    if let saved = draft.saved {
                        Section("Enregistrée dans Playlists") { ListLink(p: saved) }
                    } else if !draft.ids.isEmpty {
                        selection
                    }
                }
                Section { NavigationLink("Écoutes récentes") { History() } }
                if !mixes.isEmpty {
                    Section("Mixes de la bibliothèque") { ForEach(mixes) { item in ListLink(p: item) } }
                }
            }
            .navigationTitle("Pour toi")
            .scrollContentBackground(.hidden).background(ink)
            .scrollDismissesKeyboard(.interactively)
            .sheet(isPresented: $picking) {
                TrackPicker(existing: draft.ids, localOnly: true) { ids in
                    draft.ids += ids
                    draft.swaps.removeAll { ids.contains($0) }
                }
            }
            .alert("Générer une nouvelle sélection ?", isPresented: $confirming) {
                Button("Remplacer l’aperçu") { draft.generate(lib) }
                Button("Garder l’aperçu", role: .cancel) {}
            } message: { Text("Les playlists déjà enregistrées seront conservées.") }
        }
    }

    private var requestSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                Label("Crée ta playlist", systemImage: "sparkles")
                    .font(.title3.bold()).foregroundStyle(mint)
                TextField("Ex. 15 titres italiens sans rap", text: $draft.prompt, axis: .vertical)
                    .focused($typing).lineLimit(2...5)
                    .padding(12).background(ink.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("Décris ta playlist en français ou en italien")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        idea("Italie", "Musica italiana anni 90")
                        idea("Sport", "Pour faire du sport")
                        idea("Favoris", "Mes favoris")
                        idea("Détente", "Musique calme")
                        idea("Soirée", "Titres pour danser")
                    }
                }
                DisclosureGroup("Options et exclusions", isExpanded: $advanced) {
                    options
                }.font(.subheadline.weight(.medium))
            }.padding(.vertical, 6).disabled(draft.pending)
                .listRowBackground(mint.opacity(0.09))
            Button {
                typing = false
                if draft.pending { draft.cancel() }
                else if !draft.ids.isEmpty && draft.saved == nil { confirming = true }
                else { draft.generate(lib) }
            } label: {
                Label(draft.pending ? "Annuler la recherche" : (draft.ids.isEmpty ? "Proposer une playlist" : "Nouvelle proposition"),
                      systemImage: draft.pending ? "stop.circle" : "sparkles")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(ink)
            if draft.pending { ProgressView("Sélection en cours…") }
            if !draft.note.isEmpty { Text(draft.note).font(.footnote).foregroundStyle(.secondary) }
            if !advanced && (draft.needsTempo || draft.scanning) {
                Button(draft.scanning ? "Arrêter l’analyse" : "Analyser les tempos des MP3") { draft.analyzeTempos(lib) }
                if !draft.scanning { Text("Garde Auralis ouvert, puis relance la sélection.").font(.caption).foregroundStyle(.secondary) }
            }
            if !advanced && !draft.progress.isEmpty {
                Text(draft.progress).font(.caption).foregroundStyle(.secondary)
            }
        } header: {
            Text("Français ou italien · \(lib.available.count) titres locaux")
        } footer: {
            if draft.prompt.isEmpty && draft.ids.isEmpty { Text("Sans consigne, Auralis te prépare un mix varié de tes fichiers.") }
        }
    }

    private func idea(_ title: String, _ query: String) -> some View {
        Button(title) { draft.prompt = query; typing = false }.buttonStyle(.bordered).font(.subheadline)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            Stepper("\(draft.count) titres", value: $draft.count, in: 1...200)
            Text("Un nombre de titres écrit dans ta demande est prioritaire.").font(.caption).foregroundStyle(.secondary)
            TextField("À exclure, séparés par des virgules", text: $draft.exclude)
                .textFieldStyle(.roundedBorder).autocorrectionDisabled()
            Toggle("Favoris uniquement", isOn: $draft.favoritesOnly)
            Toggle("Éviter les 20 dernières écoutes", isOn: $draft.avoidRecent)
            Toggle("Varier les artistes", isOn: $draft.variety)
            Picker("Assistant", selection: $draft.assistant) {
                Text("Local et rapide").tag(0)
                Text("IA de l’iPhone").tag(1)
                if lib.pc != nil { Text("Ollama sur PC").tag(2) }
            }.pickerStyle(.menu)
            Text(draft.assistant == 2 ? "Seule la demande est envoyée au PC associé." :
                "La sélection reste sur l’iPhone. Langue et style sont estimés à partir des informations de tes fichiers.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Button(draft.scanning ? "Arrêter l’analyse" : "Analyser les tempos manquants") {
                draft.analyzeTempos(lib)
            }.buttonStyle(.bordered)
            Text(draft.progress.isEmpty ? "Pour filtrer par tempo, écris par exemple « 110 à 125 BPM ». Garde Auralis ouvert pendant l’analyse." : draft.progress)
                .font(.caption).foregroundStyle(.secondary)
        }.padding(.top, 12)
    }

    private var selection: some View {
        let songs = results
        let total = songs.reduce(0.0) { $0 + $1.duration }
        return Section {
            TextField("Nom de la playlist", text: $draft.name).textFieldStyle(.roundedBorder)
            StartButtons(items: songs)
            Button { save(songs) } label: {
                Label("Enregistrer dans Playlists", systemImage: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: 40)
            }.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(ink)
                .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || songs.isEmpty)
            Button { picking = true } label: { Label("Ajouter d’autres titres", systemImage: "plus") }
            ForEach(songs) { song in
                HStack(spacing: 8) {
                    Button { lib.player.play(songs, from: song) } label: {
                        HStack(spacing: 10) {
                            Art(t: song)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(song.display).fontWeight(.medium).lineLimit(1)
                                Text(song.artist.isEmpty ? clock(song.duration) : song.artist)
                                    .lineLimit(1).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if !draft.swaps.isEmpty {
                        Button { draft.replace(song.id) } label: {
                            Image(systemName: "arrow.triangle.2.circlepath").frame(width: 40, height: 44)
                        }.accessibilityLabel("Remplacer " + song.display).buttonStyle(.borderless)
                    }
                    Button { draft.ids.removeAll { $0 == song.id } } label: {
                        Image(systemName: "minus.circle").frame(width: 36, height: 44)
                    }.accessibilityLabel("Retirer " + song.display).buttonStyle(.borderless)
                }
            }.onMove { from, to in draft.ids.move(fromOffsets: from, toOffset: to) }
        } header: {
            HStack {
                Text("Aperçu · \(songs.count) titres · \(clock(total))")
                Spacer()
                EditButton()
            }
        } footer: { Text("Touche un titre pour l’écouter. Retirer un titre de l’aperçu garde le MP3 sur ton iPhone.") }
        .disabled(draft.pending)
    }

    private func save(_ songs: [Song]) {
        let title = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let list = Playlist(name: title, trackIds: songs.map(\.id))
        guard lib.insertNew(list) else { return }
        draft.saved = list
        draft.ids = []
        draft.swaps = []
        draft.name = ""
        draft.note = ""
    }
}
