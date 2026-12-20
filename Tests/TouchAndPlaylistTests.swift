import AVFoundation
import XCTest
@testable import Auralis

final class TouchAndPlaylistTests: XCTestCase {
    // All audio is generated locally. No microphone, network or real music.
    private func signal(rate: Double = 44100, stereo: Bool = false) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: stereo ? 2 : 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * 12)))
        buffer.frameLength = buffer.frameCapacity
        let channels = try XCTUnwrap(buffer.floatChannelData)
        for channel in 0..<Int(format.channelCount) {
            for i in 0..<Int(buffer.frameLength) { channels[channel][i] = 0 }
            for (start,freq) in Self.markers {
                for j in 0..<Int(rate * 0.16) {
                    let t = Double(j) / rate
                    let wave = 0.65 * sin(2 * Double.pi * freq * t) * exp(-24 * t)
                    channels[channel][Int(start * rate) + j] = Float(wave)
                }
            }
        }
        let output = try AVAudioFile(forWriting: url, settings: format.settings)
        try output.write(from: buffer)
        return url
    }

    private static let markers: [(Double,Double)] = [
        (0.24,75), (0.76,1700), (1.2,90), (1.86,1500), (3.00,62),
        (4.20,75), (5.10,2000), (7.98,85), (8.42,73), (9.22,1700), (11.30,85)
    ]

    func testPulsesAndRests() throws {
        for rate in [32000.0,44100.0,48000.0] {
            let url = try signal(rate: rate, stereo: rate != 32000)
            defer { try? FileManager.default.removeItem(at: url) }
            let chunk = try PulseDetector.scan(url, from: 0, through: 8)
            let next = try PulseDetector.scan(url, from: 8, through: 12)
            let pulses = chunk + next
            XCTAssertEqual(pulses.count, Self.markers.count)
            for (pulse, expected) in zip(pulses, Self.markers) {
                XCTAssertEqual(pulse.time, expected.0, accuracy: 0.025)
                XCTAssertEqual(pulse.bass, expected.1 < 140)
                XCTAssertTrue(pulse.level > 0 && pulse.level <= 1)
                XCTAssertTrue((0...1).contains(pulse.sharpness))
            }
            XCTAssertTrue(try PulseDetector.scan(url, from: 5.5, through: 7.7).isEmpty)
            XCTAssertEqual(try PulseDetector.scan(url, from: 7.7, through: 12).count, 4)
        }
    }

    func testRecordingCodes() {
        XCTAssertEqual(MusicTouch.recordingCode("be-abc-24-00123"), "BEABC2400123")
        XCTAssertNil(MusicTouch.recordingCode("un morceau sans code"))
        XCTAssertNil(MusicTouch.recordingCode("000000000000"))
        XCTAssertNil(MusicTouch.recordingCode("BEABC2400123+"))
    }

    func testV5DatabaseCompatibility() throws {
        let sample = #"{"tracks":[{"id":"a","title":"Luce","artist":"Band","album":"","genre":"Pop","year":1995,"duration":185,"bpm":0,"favorite":true,"file":"sample.mp3","aliases":[]}],"playlists":[{"id":"b","name":"Mes titres","kind":"Perso","trackIds":["a"]}],"automix":true}"#
        let db = try JSONDecoder().decode(CollectionDB.self, from: Data(sample.utf8))
        XCTAssertNil(db.tracks.first?.language)
        XCTAssertEqual(db.playlists.first?.trackIds, ["a"])
        XCTAssertTrue(db.automix)
    }

    @MainActor func testSwapDoesNotDuplicate() {
        let draft = PlaylistDraft()
        draft.ids = ["a","b"]
        draft.swaps = ["b","c","d"]
        draft.replace("a")
        XCTAssertEqual(draft.ids, ["c","b"])
        draft.replace("c")
        XCTAssertEqual(draft.ids, ["d","b"])
        draft.replace("d")
        XCTAssertEqual(draft.ids, ["d","b"])
    }

    func testPlannerBridge() throws {
        let a = Song(id: "a", title: "Notte", artist: "Le Stelle", genre: "Dance", file: "a.mp3", group: "Italiane")
        let b = Song(id: "b", title: "Luce", artist: "Altra Band", genre: "Dance", file: "b.mp3", group: "Italiane")
        let db = CollectionDB(tracks: [a,b])
        let input = MixRequest(db: db, query: "12 brani italiani senza Le Stelle", hints: "Le Stelle",
                               limit: 5, analysis: [:], recent: [], favoritesOnly: false,
                               avoidRecent: false, exclude: "", variety: true, skip: [])
        let plan: MixPlan = try Rules().call("playlistPlan", input)
        XCTAssertEqual(plan.ids, ["b"])
        XCTAssertEqual(plan.count, 12)
        XCTAssertTrue(plan.alternates.isEmpty)
    }
}
