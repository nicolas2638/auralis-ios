import XCTest
import AVFoundation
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
        lib.player.seek(1.5)
        XCTAssertEqual(lib.player.elapsed,1.5,accuracy:0.05)
        lib.player.pause()
        XCTAssertFalse(lib.player.playing)
        let restored=try JSONDecoder().decode(CollectionDB.self,from:Data(contentsOf:lib.database))
        XCTAssertEqual(restored.tracks.filter{$0.id==song.id}.count,1)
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
