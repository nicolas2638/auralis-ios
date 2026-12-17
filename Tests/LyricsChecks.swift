import XCTest
@testable import Auralis

final class LyricsChecks:XCTestCase {
    @MainActor func testLyricsFirstPlayThenOffline() async throws{
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite=UUID().uuidString
        let prefs=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer{try? FileManager.default.removeItem(at:dir);prefs.removePersistentDomain(forName:suite)}
        var calls=0
        let cache=OfflineLyrics(folder:dir,prefs:prefs){ request in
            calls+=1
            let link=try XCTUnwrap(request.url)
            XCTAssertEqual(link.host,"lrclib.net")
            XCTAssertEqual(link.path,"/api/search")
            XCTAssertFalse(link.absoluteString.contains("private.mp3"))
            XCTAssertTrue(link.absoluteString.contains("%2B"))
            let mock=#"[{"artistName":"Autre","trackName":"Luce + été","duration":180,"syncedLyrics":"[00:02.30]wrong"},{"artistName":"Alpha","trackName":"Luce + ete","duration":180,"plainLyrics":"Texte"},{"artistName":"Alpha","trackName":"Luce + été","duration":181,"syncedLyrics":"[00:03.00]Test local"}]"#
            return (Data(mock.utf8),HTTPURLResponse(url:link,statusCode:200,httpVersion:nil,headerFields:nil)!)
        }
        let song=Song(id:"file-key",title:"Luce + été",artist:"Alpha",duration:180,file:"private.mp3")
        cache.enqueue(song);cache.enqueue(song)
        for _ in 0..<50 {
            if !cache.text(song).isEmpty { break }
            try await Task.sleep(nanoseconds:20_000_000)
        }
        XCTAssertEqual(calls,1)
        XCTAssertEqual(cache.text(song),"[00:03.00]Test local")
        let reboot=OfflineLyrics(folder:dir,prefs:prefs){_ in XCTFail("Unnecessary lookup");throw URLError(.notConnectedToInternet)}
        reboot.enqueue(song)
        XCTAssertEqual(reboot.text(song),"[00:03.00]Test local")
        var copy=song;copy.lyrics="Mon import"
        XCTAssertEqual(reboot.text(copy),"Mon import")
        reboot.clear()
        reboot.automatic=false;reboot.enqueue(song)
        await Task.yield()
        XCTAssertTrue(reboot.text(song).isEmpty)
        XCTAssertEqual(reboot.text(copy),"Mon import")
    }
    @MainActor func testLyricsVersionAndPlainText() throws{
        let raw=#"[{"trackName":"Essai","artistName":"Alpha","duration":298,"syncedLyrics":"[00:01.00]Test"},{"trackName":"Essai","artistName":"Alpha","duration":151,"plainLyrics":"Texte simple"}]"#
        let rows=try JSONDecoder().decode([OfflineLyrics.Match].self,from:Data(raw.utf8))
        let song=Song(id:"k",title:"Essai",artist:"Alpha",duration:150)
        XCTAssertEqual(OfflineLyrics.choose(rows,song),"Texte simple")
        var unknown=song;unknown.artist="Autre";XCTAssertNil(OfflineLyrics.choose(rows,unknown))
    }
}
