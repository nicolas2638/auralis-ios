import XCTest
import AVFoundation
import WebKit
@testable import Auralis

final class Checks:XCTestCase {
    @MainActor func testImportPlaybackAndLists() throws {
        let lib=Library()
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("Gigi - Estate.wav")
        let format=try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate:44100,channels:1))
        let buffer=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:44100))
        buffer.frameLength=44100
        for n in 0..<44100{buffer.floatChannelData![0][n]=0.005*sin(Float(n)*0.0627)}
        do{
            let file=try AVAudioFile(forWriting:url,settings:format.settings)
            for _ in 1...4{try file.write(from:buffer)}
        }
        let song=try FileImport.scan(url,name:url.lastPathComponent,group:"Italia")
        XCTAssertEqual(song.artist,"Gigi")
        XCTAssertEqual(song.title,"Estate")
        XCTAssertEqual(song.duration,4,accuracy:0.1)
        let state=#"{"tracks":[{"id":"abc","title":"Estate","artist":"Gigi","favorite":true}],"playlists":[{"id":"p","name":"Week-end","trackIds":["abc"]}],"settings":{"automix":true}}"#
        let custom=#"{"playlists":[{"name":"Mes titres","id":"z","tracks":[{"provider":"library","id":"abc"}]}]}"#
        try lib.merge([], [custom,state])
        try lib.merge([song])
        lib.refresh()
        XCTAssertTrue(lib.song(song.id)?.favorite==true)
        XCTAssertEqual(lib.db.playlists.first{$0.name=="Mes titres"}?.trackIds,[song.id])
        XCTAssertFalse(lib.mixes.isEmpty)
        XCTAssertEqual(lib.selection("Canzoni italiane",hints:"").first?.id,song.id)
        XCTAssertEqual(lib.selection("Mes favoris",hints:"").first?.id,song.id)
        XCTAssertThrowsError(try lib.merge([],["<html>"]))
        XCTAssertFalse(lib.db.playlists.isEmpty)
        XCTAssertGreaterThan(Catalog.snapshot.count,1000)
        lib.player.play([song])
        XCTAssertNotNil(lib.player.current)
        XCTAssertTrue(lib.player.playing)
        let scan=try XCTUnwrap(SoundPrint.scan(url))
        XCTAssertTrue(scan.gain>0 && scan.gain<=1)
        lib.player.log.eq=[-2,2,1]
        lib.player.applySound()
        XCTAssertTrue(lib.dj().contains{$0.id==song.id})
        lib.player.sleep(15)
        XCTAssertNotNil(lib.player.sleepUntil)
        lib.player.finishSleep()
        XCTAssertFalse(lib.player.playing)
        lib.player.resume()
        lib.player.seek(1.5)
        XCTAssertEqual(lib.player.elapsed,1.5,accuracy:0.05)
        let lyra=LyraSession()
        lyra.attach(lib.player)
        lyra.updateFocus(isPlaying:false)
        XCTAssertTrue(lib.player.playing)
        lyra.updateFocus(isPlaying:true)
        XCTAssertTrue(lyra.ownsAudio)
        XCTAssertTrue(lib.player.hasWebAudio)
        XCTAssertFalse(lib.player.playing)
        XCTAssertEqual(lib.player.current?.id,song.id)
        lib.player.resume()
        XCTAssertTrue(lib.player.playing)
        XCTAssertFalse(lib.player.hasWebAudio)
        XCTAssertFalse(lyra.ownsAudio)
        lib.player.pause()
        XCTAssertFalse(lib.player.playing)
        lib.player.restart(song,library:[song])
        XCTAssertGreaterThan(lib.player.elapsed,0.8)
        lib.player.pause()
        let restored=try JSONDecoder().decode(CollectionDB.self,from:Data(contentsOf:lib.database))
        XCTAssertEqual(restored.tracks.filter{$0.id==song.id}.count,1)
    }
    @MainActor func testLyraPlayerIsLazyAndPersistent()throws{
        let session=LyraSession()
        session.select(1)
        XCTAssertNil(session.webView)
        session.prepareBrowser() // Exercise navigation without a remote site in CI.
        let first=try XCTUnwrap(session.webView)
        XCTAssertNil(first.url)
        XCTAssertTrue(first.configuration.allowsInlineMediaPlayback)
        session.select(4)
        session.select(0)
        session.select(4)
        XCTAssertTrue(session.webView === first)
        XCTAssertEqual(session.tab,4)
        session.changeZoom()
        XCTAssertEqual(first.pageZoom,0.72,accuracy:0.01)
        session.close()
        XCTAssertNil(session.webView)
        XCTAssertEqual(session.tab,0)
        XCTAssertFalse(session.playing)
        XCTAssertFalse(session.ownsAudio)
    }

    @MainActor func testLyraNavigation()throws{
        XCTAssertTrue(LyraSession.allowed(LyraSession.home))
        XCTAssertTrue(LyraSession.allowed(try XCTUnwrap(URL(string:"https://listen.lyramusic.app/auth?showGuest=true&screen=Main"))))
        for link in ["lyra://play","http://listen.lyramusic.app/", "https://listen.lyramusic.app.example.com", "https://listen.lyramusic.app:9999", "https://evil@listen.lyramusic.app/","file:///tmp/x"]{
            XCTAssertFalse(LyraSession.allowed(try XCTUnwrap(URL(string:link))))
        }
    }

    @MainActor func testLyraImportsOffline()throws{
        let lib=Library()
        let raw=#"{"playlists":[{"id":"al","name":"Été","entries":[{"title":"Titolo","artist":"Piano"},{"title":"Encore","artist":"Trio"}]},{"id":"bl","name":"Bal","entries":[{"title":"Titolo","artist":"Piano"}]}]}"#
        let sample=Song(id:"lyra-fixture-local",title:"Titolo",artist:"Piano",file:"fixture-local.wav")
        try lib.merge([sample],[raw])
        let results=lib.lyraSongs(matching:"PiAnO")
        XCTAssertEqual(results.map{$0.id},[sample.id])
        XCTAssertTrue(results.first?.playable==true)
        XCTAssertFalse(lib.lyraSongs(matching:"Trio").first?.playable ?? true)
        XCTAssertTrue(lib.lyraSongs(matching:"unmatched-search").isEmpty)
    }

    func testOnlyPrivateQR()throws{
        let hex=String(repeating:"0",count:64)
        let query=":9900&pin="+hex+"&token="+hex
        XCTAssertThrowsError(try Computer(code:"auralis://pair?host=example.com"+query))
        XCTAssertThrowsError(try Computer(code:"auralis://pair?host=8.8.8.8"+query))
        let pc=try Computer(code:"auralis://pair?host=192.168.1.12"+query)
        XCTAssertEqual(pc.request("file/1").url?.absoluteString,"https://192.168.1.12:9900/file/1")
        pc.close()
    }
}
