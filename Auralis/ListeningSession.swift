import SwiftUI
import ActivityKit
import UIKit

@available(iOS 17.0, *)
@MainActor final class ListeningSession: ObservableObject {
    static let shared = ListeningSession()
    typealias Live = Activity<ListeningAttributes>
    private var activity: Live?
    @Published private(set) var status = ""
    @Published var enabled = UserDefaults.standard.bool(forKey: "live.enabled52") {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "live.enabled52")
            if enabled { retry() } else { end(); status = "" }
        }
    }
    @Published var showLyrics = UserDefaults.standard.object(forKey: "live.words52") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(showLyrics, forKey: "live.words52")
            invalidateText()
        }
    }
    private weak var library: Library?
    private var blocked = false
    private var lastFile = ""
    private var revision = -1
    private var lines = [Line]()
    private var published: Key?
    private var lastUpdate = Date.distantPast
    private var anchor: Date?
    private var pendingUpdate: Task<Void, Never>?
    private var pausedAt: Date?
    private var pauseExpiry: Task<Void, Never>?
    private var isTesting: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    private struct Key: Equatable {
        let song: String
        let playing: Bool
        let index: Int?
        let duration: Int
        let showLyrics: Bool
    }

    func attach(_ lib: Library) {
        guard !isTesting else { return }
        if library !== lib {
            library = lib
            // Clear previous sessions left behind by a crash or force quit.
            for old in Live.activities {
                Task { await old.end(nil, dismissalPolicy: .immediate) }
            }
            lib.player.onLiveTick = { [weak self] in self?.sync() }
            lib.player.onLiveEnd = { [weak self] in self?.end() }
        }
        sync()
    }

    func retry() {
        blocked = false
        published = nil
        sync()
    }

    func invalidateText() {
        revision = -1
        published = nil
        sync()
    }

    func end() {
        pendingUpdate?.cancel()
        pendingUpdate = nil
        pauseExpiry?.cancel()
        pauseExpiry = nil
        pausedAt = nil
        if let old = activity { Task { await old.end(nil, dismissalPolicy: .immediate) } }
        activity = nil
        lastFile = ""
        lines = []
        published = nil
        anchor = nil
        if enabled { status = "Prêt pour le prochain morceau" }
    }

    func sync() {
        guard enabled, !isTesting, let lib = library else { return }
        let player = lib.player
        guard !player.hasWebAudio, let song = player.current, song.file != nil else {
            if activity != nil { end() }
            if status != "Lance un fichier local pour démarrer." { status = "Lance un fichier local pour démarrer." }
            return
        }
        if let current = activity, current.activityState == .dismissed || current.activityState == .ended {
            end()
            blocked = true
            status = "Activité fermée. Tu peux la relancer."
        }
        guard !blocked else { return }
        if activity == nil {
            guard player.playing else { status = "La lecture est en pause."; return }
            guard UIApplication.shared.applicationState == .active else { return }
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                blocked = true
                status = "Autorise les activités en direct pour Auralis dans les réglages de l’iPhone."
                return
            }
        }
        let now = Date()
        if player.playing {
            pausedAt = nil
            pauseExpiry?.cancel()
            pauseExpiry = nil
        } else if pausedAt == nil {
            pausedAt = now
            pauseExpiry = Task { [weak self] in
                do { try await Task.sleep(nanoseconds: 300_000_000_000) } catch { return }
                if let self, self.pausedAt == now { self.end() }
            }
        }
        let lyrics = OfflineLyrics.shared
        if lastFile != song.id || revision != lyrics.revision {
            lines = showLyrics ? SyncedText.parse(lyrics.text(lib.song(song.id) ?? song)) : []
            lastFile = song.id
            revision = lyrics.revision
            published = nil
        }
        let time = max(0, player.elapsed)
        let active = SyncedText.active(lines, at: time)
        let length = player.duration.isFinite ? Int(min(864000, max(0, player.duration))) : 0
        let key = Key(song: song.id, playing: player.playing, index: active, duration: length, showLyrics: showLyrics)
        let expected = player.playing ? now.addingTimeInterval(-time) : Date(timeIntervalSince1970: time)
        let seek = anchor.map { abs(expected.timeIntervalSince($0)) > 1.15 } ?? true
        let changedTrack = published?.song != song.id || published?.playing != player.playing
        guard published != key || seek else { return }
        // Local ActivityKit updates only at line boundaries or a transport change.
        if !changedTrack && player.playing && now.timeIntervalSince(lastUpdate) < 0.65 { return }
        let timed = lines.first?.time != nil
        let current: String
        var next = ""
        if !showLyrics {
            current = player.playing ? "En écoute" : "En pause"
        } else if timed {
            current = active.map { lines[$0].text } ?? ""
            let upcoming = (active ?? -1) + 1
            if lines.indices.contains(upcoming) { next = lines[upcoming].text }
        } else {
            current = lines.isEmpty ? "Paroles synchronisées indisponibles" : "Paroles sans minutage · Ouvrir le texte"
        }
        let state = ListeningAttributes.ContentState(title: song.display, artist: song.artist, line: current,
            following: next, playing: player.playing, elapsed: time, duration: player.duration, hasTiming: timed, now: now)
        let staleDate = player.playing ? (length > 0 ? state.end.addingTimeInterval(8) : now.addingTimeInterval(3600))
                                       : (pausedAt ?? now).addingTimeInterval(300)
        let content = ActivityContent(state: state, staleDate: staleDate)
        if let live = activity {
            pendingUpdate?.cancel()
            pendingUpdate = Task {
                guard !Task.isCancelled else { return }
                await live.update(content)
            }
        } else {
            do {
                activity = try Live.request(attributes: ListeningAttributes(session: UUID()), content: content, pushType: nil)
            } catch {
                blocked = true
                status = "Démarrage impossible. Vérifie les activités en direct et l’extension AuralisWidgets."
                return
            }
        }
        published = key
        anchor = expected
        lastUpdate = now
        let newStatus = !player.playing ? "En pause" : (timed ? "Paroles synchronisées" : "Titre et artiste en direct")
        if status != newStatus { status = newStatus }
    }
}

@available(iOS 17.0, *)
struct StandByControls: View {
    @ObservedObject private var live = ListeningSession.shared
    @EnvironmentObject var lib: Library
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $live.enabled) {
                Label("Paroles en veille", systemImage: "moon.stars.fill").font(.headline)
            }
            if live.enabled {
                Toggle("Afficher les paroles", isOn: $live.showLyrics).font(.subheadline)
                HStack {
                    Text(live.status).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Relancer") { live.attach(lib); live.retry() }.buttonStyle(.bordered)
                }
                Text("Lance un MP3, pose l’iPhone en charge sur la tranche et verrouille-le. Touche l’activité Auralis pour l’agrandir. Le rythme des mises à jour dépend d’iOS.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Affiche le titre et les paroles synchronisées sur l’écran verrouillé et dans En veille. Ils seront visibles sans déverrouiller l’iPhone.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.onAppear { live.attach(lib) }
    }
}
