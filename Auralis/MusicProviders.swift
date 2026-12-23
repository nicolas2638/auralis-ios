import Foundation

/// Modèles indépendants des API : aucune connexion distante n'est implicite.
enum MusicProvider: String, CaseIterable, Codable, Identifiable {
    case localMP3 = "mp3"
    case spotify
    case appleMusic
    case youtubeMusic
    case lyra

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .localMP3: return "MP3 locaux"
        case .spotify: return "Spotify"
        case .appleMusic: return "Apple Music"
        case .youtubeMusic: return "YouTube Music"
        case .lyra: return "Lyra"
        }
    }
}

enum ProviderConnectionStatus: String, Codable {
    case notConfigured
    case disconnected
    case connecting
    case connected
    case unavailable
}

struct MusicSearchScope: Codable, Equatable {
    /// nil signifie « Toutes les plateformes activées ».
    var selectedProvider: MusicProvider?
}

struct UnifiedPlaylistReference: Identifiable, Codable, Equatable {
    let provider: MusicProvider
    let remoteID: String
    var name: String
    var artworkURL: URL?
    /// Chemin local d'une couverture personnalisée, réservé aux playlists MP3.
    var localArtworkFilename: String?

    var id: String { provider.rawValue + ":" + remoteID }
}

struct UnifiedMusicSearchResult: Identifiable, Codable {
    let provider: MusicProvider
    let remoteID: String
    let title: String
    let artist: String?
    let artworkURL: URL?

    var id: String { provider.rawValue + ":" + remoteID }
}
