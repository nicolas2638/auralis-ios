import SwiftUI
import AVFoundation
import MediaPlayer
import UniformTypeIdentifiers

@main
struct AuralisApp: App {
    @StateObject private var music = MusicLibrary()
    var body: some Scene {
        WindowGroup {
            MusicHome().environmentObject(music).preferredColorScheme(.dark)
        }
    }
}

struct Song: Identifiable, Hashable {
    let name: String
    var id: String { name }
    var title: String { URL(fileURLWithPath: name).deletingPathExtension().lastPathComponent }
}

final class MusicLibrary: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var songs: [Song] = []
    @Published var selected: Song?
    @Published var playing = false
    @Published var progress: Double = 0
    @Published var duration: Double = 0
    @Published var generated: [Song] = []
    @Published var favorites: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
    private var player: AVAudioPlayer?
    private var ticker: Timer?
    private let folder: URL

    override init() {
        folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Music", isDirectory: true)
        super.init()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        MPRemoteCommandCenter.shared().playCommand.addTarget { [weak self] _ in self?.resume(); return .success }
        MPRemoteCommandCenter.shared().pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        MPRemoteCommandCenter.shared().nextTrackCommand.addTarget { [weak self] _ in self?.next(); return .success }
        MPRemoteCommandCenter.shared().previousTrackCommand.addTarget { [weak self] _ in self?.previous(); return .success }
        MPRemoteCommandCenter.shared().changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(event.positionTime)
            return .success
        }
        reload()
    }
    func reload() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        songs = urls.filter { ["mp3","m4a","aac","wav","aiff","caf"].contains($0.pathExtension.lowercased()) }
            .map { Song(name: $0.lastPathComponent) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    func importFiles(_ urls: [URL]) {
        for source in urls {
            guard source.startAccessingSecurityScopedResource() else { continue }
            defer { source.stopAccessingSecurityScopedResource() }
            let target = folder.appendingPathComponent(source.lastPathComponent)
            if !FileManager.default.fileExists(atPath: target.path) {
                try? FileManager.default.copyItem(at: source, to: target)
            }
        }
        reload()
    }
    func play(_ song: Song) {
        do {
            player?.stop()
            let audio = try AVAudioPlayer(contentsOf: folder.appendingPathComponent(song.name))
            audio.delegate = self
            audio.prepareToPlay()
            audio.play()
            player = audio
            selected = song
            playing = true
            duration = audio.duration
            progress = 0
            ticker?.invalidate()
            ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                guard let self, let audio = self.player else { return }
                self.progress = audio.currentTime
                self.updateNowPlaying()
            }
            updateNowPlaying()
        } catch { playing = false }
    }
    func makePlaylist(_ prompt: String) {
        let q = prompt.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased()
        let italian = ["italien", "italiana", "italiano", "italiane", "italia", "gigi", "ramazzotti", "celentano"]
        let french = ["francais", "francaise", "francia", "francese", "stromae", "orelsan", "jul"]
        let party = ["soiree", "fete", "festa", "dance", "danser", "ballare", "disco", "techno"]
        let calm = ["calme", "relax", "tranquille", "dolce", "piano", "chill", "lento"]
        let keywords = q.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            .filter { $0.count > 3 && !["playlist", "musique", "musica", "chanson", "canzoni", "creami", "cree", "pour", "avec", "delle", "della"].contains($0) }
        let number = Int(q.split(whereSeparator: { !$0.isNumber }).first.map(String.init) ?? "") ?? 25
        let wantsItalian = italian.contains { q.contains($0) }
        let wantsFrench = french.contains { q.contains($0) }
        let wantsParty = party.contains { q.contains($0) }
        let wantsCalm = calm.contains { q.contains($0) }
        func score(_ song: Song) -> Int {
            let name = song.title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased()
            var points = keywords.reduce(0) { $0 + (name.contains($1) ? 5 : 0) }
            if wantsItalian && italian.contains(where: { name.contains($0) }) { points += 10 }
            if wantsFrench && french.contains(where: { name.contains($0) }) { points += 10 }
            if wantsParty && party.contains(where: { name.contains($0) }) { points += 7 }
            if wantsCalm && calm.contains(where: { name.contains($0) }) { points += 7 }
            if favorites.contains(song.id) { points += 1 }
            return points
        }
        let scored: [(song: Song, points: Int)] = songs.map { song in
            (song: song, points: score(song))
        }
        let matches = scored.filter { item in item.points > 0 }
        let ranked = matches.sorted { left, right in
            if left.points != right.points { return left.points > right.points }
            return left.song.title.localizedStandardCompare(right.song.title) == .orderedAscending
        }
        generated = ranked.prefix(max(1, min(number, 100))).map { item in item.song }
    }
    func pause() { player?.pause(); playing = false; updateNowPlaying() }
    func resume() { player?.play(); playing = player?.isPlaying ?? false; updateNowPlaying() }
    func toggle() { playing ? pause() : resume() }
    func seek(_ seconds: Double) {
        guard let player else { return }
        player.currentTime = max(0, min(seconds, player.duration))
        progress = player.currentTime
        updateNowPlaying()
    }
    func next() {
        guard !songs.isEmpty else { return }
        let index = songs.firstIndex(where: { $0.id == selected?.id }) ?? -1
        play(songs[(index + 1) % songs.count])
    }
    func previous() {
        guard !songs.isEmpty else { return }
        let index = songs.firstIndex(where: { $0.id == selected?.id }) ?? 0
        play(songs[(index - 1 + songs.count) % songs.count])
    }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { next() }
    func toggleFavorite(_ song: Song) {
        if favorites.contains(song.id) { favorites.remove(song.id) } else { favorites.insert(song.id) }
        UserDefaults.standard.set(Array(favorites), forKey: "favorites")
    }
    private func updateNowPlaying() {
        guard let selected else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: selected.title,
            MPMediaItemPropertyArtist: "Auralis · Fichier local",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: progress,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
    }
}

struct MusicHome: View {
    @EnvironmentObject private var music: MusicLibrary
    @State private var importing = false
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var showForYou = false
    @State private var playlistPrompt = ""
    private let accent = Color(red: 0.71, green: 0.86, blue: 0.76)
    private var filtered: [Song] {
        music.songs.filter { (!favoritesOnly || music.favorites.contains($0.id)) &&
            (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)) }
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Text("auralis").font(.largeTitle.bold())
                    Text(".").font(.largeTitle.bold()).foregroundStyle(accent)
                    Spacer()
                    Button { importing = true } label: { Label("Ajouter", systemImage: "plus.circle.fill") }
                        .tint(accent)
                }.padding(.horizontal).padding(.top, 12)
                Text("Ta musique, sans compte et sans connexion").font(.subheadline)
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
                Button { showForYou.toggle() } label: {
                    Label("Pour toi · Créer une playlist (FR / IT)", systemImage: "sparkles")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.tint(accent).padding(.horizontal).padding(.top, 12)
                if showForYou {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Ex. Musica italiana anni 90 per una festa", text: $playlistPrompt)
                            .textFieldStyle(.roundedBorder)
                        Button("Créer avec mes MP3") { music.makePlaylist(playlistPrompt) }
                            .buttonStyle(.borderedProminent).tint(accent)
                        Text("Sélection locale par mots-clés dans les noms de fichiers, sans IA distante.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(music.generated) { song in
                            Button { music.play(song) } label: {
                                Label(song.title, systemImage: "play.fill").lineLimit(1)
                            }.tint(.primary)
                        }
                        if !playlistPrompt.isEmpty && music.generated.isEmpty {
                            Text("Aucun morceau correspondant. Essaie un artiste ou un genre présent dans les noms de tes MP3.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding()
                }
                Picker("Bibliothèque", selection: $favoritesOnly) {
                    Text("Tous les titres").tag(false)
                    Text("Favoris").tag(true)
                }.pickerStyle(.segmented).padding()
                List {
                    if filtered.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "music.note.list").font(.largeTitle)
                            Text(music.songs.isEmpty ? "Ajoute tes musiques" : "Aucun résultat").font(.headline)
                            Text(music.songs.isEmpty ? "Appuie sur Ajouter pour importer tes MP3 depuis Fichiers." : "Essaie une autre recherche.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity).padding(.vertical, 30)
                    }
                    ForEach(filtered) { song in
                        HStack(spacing: 12) {
                            Button { music.play(song) } label: {
                                HStack {
                                    Image(systemName: music.selected == song && music.playing ? "waveform" : "music.note")
                                        .frame(width: 32).foregroundStyle(accent)
                                    Text(song.title).lineLimit(2).foregroundStyle(.primary)
                                    Spacer()
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button { music.toggleFavorite(song) } label: {
                                Image(systemName: music.favorites.contains(song.id) ? "heart.fill" : "heart")
                                    .foregroundStyle(accent)
                            }.buttonStyle(.plain).accessibilityLabel("Favori")
                        }.padding(.vertical, 5)
                    }
                }.listStyle(.plain).searchable(text: $query, prompt: "Rechercher un morceau")
                if let song = music.selected {
                    VStack(spacing: 8) {
                        Text(song.title).font(.headline).lineLimit(1)
                        Slider(value: Binding(get: { music.progress }, set: { music.seek($0) }),
                               in: 0...max(music.duration, 1)).tint(accent)
                        HStack(spacing: 36) {
                            Button { music.previous() } label: { Image(systemName: "backward.end.fill") }
                            Button { music.toggle() } label: {
                                Image(systemName: music.playing ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 44))
                            }
                            Button { music.next() } label: { Image(systemName: "forward.end.fill") }
                        }.font(.title2).foregroundStyle(accent)
                    }.padding().frame(maxWidth: .infinity)
                        .background(Color(red: 0.12, green: 0.12, blue: 0.14))
                }
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.065))
            .toolbar(.hidden, for: .navigationBar)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .mp3, .mpeg4Audio], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { music.importFiles(urls) }
            }
        }
    }
}
