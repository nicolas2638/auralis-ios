import XCTest
import AVFoundation
import JavaScriptCore
@testable import Auralis
final class V5Tests:XCTestCase{
    func testRelay() throws{
        let sent=PCPlayback(id:String(repeating:"0",count:64),position:50.25,cmd:"handoff")
        let got=try JSONDecoder().decode(PCPlayback.self,from:JSONEncoder().encode(sent))
        XCTAssertEqual(got.position,50.25)
        XCTAssertEqual(got.cmd,"handoff")
    }
    func testFingerprint()throws{
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
        defer{try? FileManager.default.removeItem(at:url)}
        let f=try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate:16000,channels:1))
        let buf=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:f,frameCapacity:80000))
        buf.frameLength=80000
        let ptr=try XCTUnwrap(buf.floatChannelData)[0]
        for j in 0..<80000{let a=Double(j)*0.000024;ptr[j]=Float(sin(Double(j)*(0.042+a)))*0.5}
        do{let af=try AVAudioFile(forWriting:url,settings:f.settings);try af.write(from:buf)}
        let key=try SoundIndex.fingerprint(url)
        let js=try SoundIndex.makeContext()
        let hit=js.objectForKeyedSubscript("soundScore")?.call(withArguments:[key,key])?.toDouble() ?? 0
        XCTAssertGreaterThan(hit,0.5)
    }
}
