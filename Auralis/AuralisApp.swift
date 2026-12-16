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
                Picker("Bibliothèque", selection: $favoritesOnly) {
                    Text("Tous les titres").tag(false)
                    Text("Favoris").tag(true)
                }.pickerStyle(.segmented).padding()
                List {
                    if filtered.isEmpty {
                        ContentUnavailableView(
                            music.songs.isEmpty ? "Ajoute tes musiques" : "Aucun résultat",
                            systemImage: "music.note.list",
                            description: Text(music.songs.isEmpty ? "Appuie sur Ajouter pour importer tes MP3 depuis Fichiers." : "Essaie une autre recherche.")
                        )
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
