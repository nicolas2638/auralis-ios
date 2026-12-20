import XCTest
@testable import Auralis

final class StandByTests: XCTestCase {
    func testMultipleStampsOffsetsAndSeeking() throws {
        let lrc = "[ti:Test]\n[offset:+200]\n[00:03,50][00:12.500]Deux\n[00:01.20]Un\n[00:05.00]\n[00:06.20]<00:06.20>Trois"
        let lines = SyncedText.parse(lrc)
        XCTAssertEqual(lines.map(\.text), ["Un", "Deux", "", "Trois", "Deux"])
        XCTAssertEqual(try XCTUnwrap(lines.first?.time), 1.0, accuracy: 0.0001)
        XCTAssertNil(SyncedText.active(lines, at: 0.9))
        XCTAssertEqual(SyncedText.active(lines, at: 3.4), 1)
        XCTAssertEqual(SyncedText.active(lines, at: 4.9), 2)
        XCTAssertEqual(SyncedText.active(lines, at: 7), 3)
        XCTAssertEqual(SyncedText.active(lines, at: 12.31), 4)
        XCTAssertEqual(SyncedText.active(lines, at: 1.25), 0)
    }

    func testPlainTextHasNoFakeTiming() {
        let lines = SyncedText.parse("A\nB\nC")
        XCTAssertEqual(lines.count, 3)
        XCTAssertNil(SyncedText.active(lines, at: 25))
        XCTAssertTrue(SyncedText.parse("[ar:Test]\n[00:01.00]").isEmpty)
        let same = SyncedText.parse("[00:01]a\n[00:01]a\n[00:01]b")
        XCTAssertEqual(same.map(\.text), ["a · b"])
    }

    func testWidgetPackaging() throws {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "NSSupportsLiveActivities") as? Bool, true)
        let dir = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let url = dir.appendingPathComponent("AuralisWidgets.appex/Info.plist")
        let p = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String:Any]
        XCTAssertEqual(p?["CFBundleIdentifier"] as? String, "be.auralis.music.widgets")
        let ext = p?["NSExtension"] as? [String:Any]
        XCTAssertEqual(ext?["NSExtensionPointIdentifier"] as? String, "com.apple.widgetkit-extension")
    }

    func testLiveActivityPayloadAndClock() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("iOS 17 requis") }
        let text = String(repeating: "🎵 \"A\" / É", count: 2000)
        let now = Date()
        let state = ListeningAttributes.ContentState(title: text, artist: text, line: text, following: text,
                                                     playing: true, elapsed: 75.5, duration: 180, hasTiming: true, now: now)
        let data = try JSONEncoder().encode(state)
        XCTAssertLessThan(data.count, 3600)
        XCTAssertEqual(state.start.timeIntervalSince(now), -75.5, accuracy: 0.01)
        XCTAssertEqual(state.end.timeIntervalSince(now), 104.5, accuracy: 0.01)
        let paused = ListeningAttributes.ContentState(title: "x", artist: "", line: "", following: "",
                                                      playing: false, elapsed: .nan, duration: .infinity, hasTiming: false)
        XCTAssertEqual(paused.elapsed, 0)
        XCTAssertGreaterThan(paused.end, paused.start)
    }

    func testUpdateLinksAreRestrictedToThisRepository() throws {
        let path = "/nicolas2638/auralis-ios/raw/" + String(repeating: "a", count: 40) + "/Distributions/Auralis-5.2.0-unsigned.ipa"
        let sha = String(repeating: "b", count: 64)
        func link(_ url: String) -> URL? { PublishedVersion(version: "5.2.0", build: 520, ipa: url, sha256: sha).download }
        XCTAssertNotNil(link("https://github.com" + path))
        XCTAssertNil(link("http://github.com" + path))
        XCTAssertNil(link("https://github.com.example.com" + path))
        XCTAssertNil(link("https://github.com" + path + "?other=1"))
        let old = try JSONDecoder().decode(PublishedVersion.self, from: Data(#"{"version":"5.1.0","build":510}"#.utf8))
        XCTAssertNil(old.download)
    }
}
