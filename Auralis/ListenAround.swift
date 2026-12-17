import SwiftUI
import Foundation
import AVFoundation
import JavaScriptCore
import Speech

// The compact index lives outside backups. Work on one file at a time.
enum SoundIndex {
    static var dir:URL{Library.storage.appendingPathComponent("SoundIndex5",isDirectory:true)}
    static func entry(_ t:Song)->URL{dir.appendingPathComponent(Data(t.id.utf8).hexDigest)}
    static func makeContext()throws->JSContext{
        guard let js=JSContext(),let path=Bundle.main.url(forResource:"Automix",withExtension:"txt") else{throw Message("Analyse indisponible.")}
        js.evaluateScript(try String(contentsOf:path,encoding:.utf8))
        return js
    }
    static func fingerprint(_ url:URL)throws->String{
        let js=try makeContext()
        let input=try AVAudioFile(forReading:url)
        let rate=input.processingFormat.sampleRate
        guard rate>=4000,rate<400000,let buffer=AVAudioPCMBuffer(pcmFormat:input.processingFormat,frameCapacity:AVAudioFrameCount(rate*4)) else{throw Message("Format non pris en charge.")}
        var key="",pcm=[Int]()
        let stop=min(input.length,Int64(rate*600))
        while input.framePosition<stop{
            try Task.checkCancellation()
            try input.read(into:buffer,frameCount:min(buffer.frameCapacity,AVAudioFrameCount(stop-input.framePosition)))
            guard let data=buffer.floatChannelData,buffer.frameLength>0 else{break}
            let count=Int(Double(buffer.frameLength)*4000/rate)
            let stereo=buffer.format.channelCount>1
            for i in 0..<count{
                let begin=Int(Double(i)*rate/4000),end=min(Int(buffer.frameLength),Int(Double(i+1)*rate/4000))
                var v:Float=0
                for j in begin..<end{v+=stereo ? (data[0][j]+data[1][j])*0.5:data[0][j]}
                let value=v/Float(max(1,end-begin))*32767
                pcm.append(value.isFinite ? Int(max(-32767,min(32767,value))):0)
            }
            if pcm.count>=512{
                let part=autoreleasepool{js.objectForKeyedSubscript("soundKey")?.call(withArguments:[pcm])?.toString() ?? ""}
                key+=part
                pcm=Array(pcm.dropFirst(part.utf16.count/3*320))
            }
        }
        guard key.utf16.count>=90 else{throw Message("Extrait trop court.")}
        return key
    }
    static func build(_ song:Song)throws{
        guard let url=song.localURL else{return}
        if FileManager.default.fileExists(atPath:entry(song).path){return}
        var path=dir
        try FileManager.default.createDirectory(at:path,withIntermediateDirectories:true)
        var v=URLResourceValues();v.isExcludedFromBackup=true;try? path.setResourceValues(v)
        try fingerprint(url).write(to:entry(song),atomically:true,encoding:.utf8)
    }
    static func match(_ url:URL,_ items:[Song])throws->Song?{
        let needle=try fingerprint(url),js=try makeContext()
        var first=0.0,second=0.0,answer:Song?
        for t in items{
            try Task.checkCancellation()
            guard let key=try? String(contentsOf:entry(t),encoding:.utf8) else{continue}
            let score=autoreleasepool{js.objectForKeyedSubscript("soundScore")?.call(withArguments:[key,needle])?.toDouble() ?? 0}
            if score>first{second=first;first=score;answer=t}
            else{second=max(second,score)}
        }
        return first>0.29 && first-second>0.055 ? answer:nil
    }
}
@MainActor final class ShortCapture:ObservableObject{
    @Published var note=""
    @Published var busy=false
    @Published var found:Song?
    private var work:Task<Void,Never>?
    private var speech:SFSpeechRecognitionTask?
    private var serial=0
    private var recognizer:SFSpeechRecognizer?
    func cancel(){serial+=1;work?.cancel();speech?.cancel();speech=nil;busy=false}
    func listen(_ lib:Library,voice:Bool=false,language:String="fr-FR"){
        guard !busy else{return}
        serial+=1
        let nonce=serial
        found=nil;busy=true;note="Autorisation du micro…"
        work=Task{
            let session=AVAudioSession.sharedInstance()
            let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
            var changed=false
            var recorder:AVAudioRecorder?
            func restore(){
                recorder?.stop();recorder=nil
                if changed{
                    try? session.setActive(false,options:.notifyOthersOnDeactivation)
                    try? session.setCategory(.playback,mode:.default);try? session.setActive(true);changed=false
                }
            }
            defer{
                restore()
                try? FileManager.default.removeItem(at:url)
                if !voice || speech==nil{busy=false}
            }
            do{
                guard await AVCaptureDevice.requestAccess(for:.audio) else{throw Message("Autorise le micro dans Réglages.")}
                if voice{
                    let allowed:SFSpeechRecognizerAuthorizationStatus=await withCheckedContinuation{continuation in
                        SFSpeechRecognizer.requestAuthorization{continuation.resume(returning:$0)}
                    }
                    recognizer=SFSpeechRecognizer(locale:Locale(identifier:language))
                    guard allowed == .authorized,recognizer?.supportsOnDeviceRecognition==true else{throw Message("Reconnaissance vocale locale indisponible pour cette langue. Vérifie les réglages de dictée.")}
                }
                try Task.checkCancellation()
                let p=lib.player
                if p.playing{p.pause()}
                try session.setCategory(.playAndRecord,mode:.default,options:[.defaultToSpeaker]);changed=true
                try session.setActive(true)
                let r=try AVAudioRecorder(url:url,settings:[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:16000,AVNumberOfChannelsKey:1,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false])
                recorder=r
                guard r.record() else{throw Message("Micro indisponible.")}
                note=voice ? "Parle maintenant · 3 s":"Écoute en cours · 6 s"
                try await Task.sleep(nanoseconds:voice ? 3000000000:6000000000)
                restore()
                note="Analyse sur cet iPhone…"
                if voice,let recognizer{
                    let audio=try Data(contentsOf:url)
                    let request=SFSpeechAudioBufferRecognitionRequest()
                    request.requiresOnDeviceRecognition=true;request.shouldReportPartialResults=false
                    let file=try AVAudioFile(forReading:url)
                    guard !audio.isEmpty,let buf=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:AVAudioFrameCount(file.length)) else{throw Message("Commande inaudible.")}
                    try file.read(into:buf)
                    speech=recognizer.recognitionTask(with:request){[weak self] result,error in
                        guard result?.isFinal==true || error != nil else{return}
                        let command=result?.bestTranscription.formattedString ?? ""
                        Task{@MainActor in
                            guard let self,self.serial==nonce,self.speech != nil else{return}
                            self.speech=nil;self.busy=false
                            self.note=Self.act(command,lib)
                        }
                    }
                    request.append(buf);request.endAudio()
                    Task{[weak self] in
                        try? await Task.sleep(nanoseconds:10000000000)
                        guard let self,self.serial==nonce,self.speech != nil else{return}
                        self.cancel();self.busy=false;self.note="Commande non reconnue."
                    }
                }else{
                    let all=lib.available
                    let match=try await Task.detached(priority:.userInitiated){try SoundIndex.match(url,all)}.value
                    try Task.checkCancellation()
                    found=match;note=match==nil ? "Aucune correspondance fiable. Essaie un autre passage.":"Morceau retrouvé"
                }
            }catch{note=error.localizedDescription}
        }
    }
    static func act(_ text:String,_ lib:Library)->String{
        let q=text.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:.current).lowercased()
        let p=lib.player
        if q.contains("suivant") || q.contains("prossim") || q.contains("avanti"){p.next();if !p.playing && p.current != nil{p.resume()}}
        else if q.contains("preced") || q.contains("indietro"){p.seek(0);p.previous();if !p.playing && p.current != nil{p.resume()}}
        else if q.contains("pause") || q.contains("pausa") || q.contains("stop"){p.pause()}
        else if q.contains("favori") || q.contains("preferit"){if let t=p.current,let s=lib.song(t.id),!s.favorite{lib.heart(s)};p.resume()}
        else if q.contains("lecture") || q.contains("reprend") || q.contains("riprendi") || q.contains("joue") || q.contains("riproduci"){if p.current != nil{p.resume()}else{p.play(lib.dj())}}
        else{return "Commande non reconnue · lecture en pause"}
        return text
    }
}

struct ListenAround:View{
    @EnvironmentObject var lib:Library
    @StateObject var mic=ShortCapture()
    @Environment(\.scenePhase) private var phase
    @State var progress=""
    @State var task:Task<Void,Never>?
    var body:some View {
        List{
            Section{
                if task==nil{
                    Button("Analyser mes fichiers"){build()}.disabled(lib.available.isEmpty || mic.busy)
                }else{Button("Arrêter l’analyse"){task?.cancel()}}
                if !progress.isEmpty{Text(progress)}
            }header:{Text("1 · Préparer la bibliothèque")}footer:{Text("Une seule analyse par fichier, sur cet iPhone. Les dix premières minutes de chaque titre sont reconnues. Garde Auralis ouvert.")}
            Section{
                Button{mic.listen(lib)}label:{Label("Écouter 6 secondes",systemImage:"mic.fill")}.disabled(mic.busy || task != nil)
                Text(mic.note)
                if let song=mic.found{SongRow(t:song,items:[song])}
            }header:{Text("2 · Identifier la musique")}footer:{Text("Compare le son ambiant aux fichiers analysés. La lecture se met en pause. L’extrait est supprimé après comparaison.")}
        }.navigationTitle("Reconnaissance").onChange(of:phase){newPhase in if newPhase == .background{mic.cancel()}}.onDisappear{task?.cancel();mic.cancel()}
    }
    func build(){
        let all=lib.available
        task=Task{
            var ok=0
            for (i,song) in all.enumerated(){
                if Task.isCancelled{break}
                progress="Analyse · \(i+1) / \(all.count)"
                let worked=await Task.detached(priority:.utility){do{try SoundIndex.build(song);return true}catch{return false}}.value
                if worked{ok+=1}
            }
            progress="\(ok) sur \(all.count) fichiers prêts";task=nil
        }
    }
}
