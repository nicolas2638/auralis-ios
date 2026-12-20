import Foundation
import ActivityKit
import AppIntents

// Shared only by the two targets. No App Group, music file or push provider.
@available(iOS 17.0, *)
struct ListeningAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let title: String
        let artist: String
        let line: String
        let following: String
        let playing: Bool
        let elapsed: Int
        let duration: Int
        let start: Date
        let end: Date
        let hasTiming: Bool

        // Cap by bytes, even for long sequences of combined characters or emoji.
        static func clipped(_ text: String, _ limit: Int) -> String {
            let clean = text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
            let value = String(String.UnicodeScalarView(clean)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard value.utf8.count > limit else { return value }
            var result = ""
            var remaining = limit - 3
            for character in value {
                let piece = String(character)
                guard piece.utf8.count <= remaining else { break }
                result.append(character)
                remaining -= piece.utf8.count
            }
            return result + "…"
        }

        init(title: String, artist: String, line: String, following: String, playing: Bool,
             elapsed: Double, duration: Double, hasTiming: Bool, now: Date = Date()) {
            self.title = Self.clipped(title, 220)
            self.artist = Self.clipped(artist, 150)
            self.line = Self.clipped(line, 370)
            self.following = Self.clipped(following, 270)
            self.playing = playing
            self.hasTiming = hasTiming
            let length = duration.isFinite ? max(0, min(864000, duration)) : 0
            let position = elapsed.isFinite ? max(0, min(elapsed, length)) : 0
            self.duration = Int(length)
            self.elapsed = Int(position)
            self.start = now.addingTimeInterval(-position)
            self.end = now.addingTimeInterval(max(0.1, length - position))
        }
    }
    let session: UUID
}

@available(iOS 17.0, *)
struct AuralisToggleIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Lecture ou pause"
    static var openAppWhenRun = false
    @MainActor func perform() async throws -> some IntentResult {
        #if !AURALIS_WIDGET
        let lib = Library.shared
        let player = lib.player
        if !player.hasWebAudio {
            if player.current != nil { player.toggle() }
            else if let last = lib.song(player.log.last), last.file != nil {
                player.restart(last, library: lib.available)
            } else if !lib.available.isEmpty { player.play(lib.available) }
        }
        #endif
        return .result()
    }
}

@available(iOS 17.0, *)
struct AuralisNextIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Morceau suivant"
    static var openAppWhenRun = false
    @MainActor func perform() async throws -> some IntentResult {
        #if !AURALIS_WIDGET
        let player = Library.shared.player
        if !player.hasWebAudio && player.current != nil { player.next() }
        #endif
        return .result()
    }
}

@available(iOS 17.0, *)
struct AuralisPreviousIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Morceau précédent"
    static var openAppWhenRun = false
    @MainActor func perform() async throws -> some IntentResult {
        #if !AURALIS_WIDGET
        let player = Library.shared.player
        if !player.hasWebAudio && player.current != nil { player.previous() }
        #endif
        return .result()
    }
}
