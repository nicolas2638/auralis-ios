import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import JavaScriptCore

struct SoundPrint:Codable {
    var gain=1.0, bpm=0.0
    var tone = -1
    var phase:Double?
    var keyName:String {
        guard (0..<24).contains(tone) else{return ""}
        return ["Do","Do♯","Ré","Mi♭","Mi","Fa","Fa♯","Sol","La♭","La","Si♭","Si"][tone%12]+(tone>=12 ? " min":" maj")
    }
    static func scan(_ url:URL)->SoundPrint?{
        guard let file=try? AVAudioFile(forReading:url),file.length>0 else{return nil}
        let rate=file.processingFormat.sampleRate
        guard rate>=4000,rate<400000 else{return nil}
        let frames=AVAudioFrameCount(min(file.length,Int64(rate*13)))
        file.framePosition=min(file.length-Int64(frames),Int64(rate*18))
        guard let buf=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:frames),
              (try? file.read(into:buf,frameCount:frames)) != nil,
              let data=buf.floatChannelData,buf.frameLength>0 else{return nil}
        let offset=Double(file.framePosition-Int64(buf.frameLength))/rate
        let n=Int(Double(buf.frameLength)*4000/rate)
        var pcm=[Int]();pcm.reserveCapacity(n)
        for i in 0..<n {
            let from=Int(Double(i)*rate/4000),end=min(Int(buf.frameLength),Int(Double(i+1)*rate/4000))
            var sum:Float=0
            for j in from..<end {sum += data[0][j]}
            pcm.append(Int(max(-32767,min(32767,sum*32767/Float(max(1,end-from))))))
        }
        guard let js=JSContext(),let source=Bundle.main.url(forResource:"Automix",withExtension:"txt"),let text=try? String(contentsOf:source) else{return nil}
        js.evaluateScript(text)
        guard let result=js.objectForKeyedSubscript("pcmJSON")?.call(withArguments:[pcm,offset])?.toString() else{return nil}
        return try? JSONDecoder().decode(SoundPrint.self,from:Data(result.utf8))
    }
}

final class Deck {
    let file:AVAudioFile,engine=AVAudioEngine(),node=AVAudioPlayerNode(),eq=AVAudioUnitEQ(numberOfBands:3),tempo=AVAudioUnitTimePitch()
    var finished:(()->Void)?
    var base=0.0,version=0
    var duration:Double {Double(file.length)/file.processingFormat.sampleRate}
    var isPlaying:Bool{node.isPlaying}
    var currentTime:Double {
        get {
            guard let t=node.lastRenderTime,let v=node.playerTime(forNodeTime:t),v.sampleRate>0 else{return base}
            return min(duration,base+Double(max(0,v.sampleTime))/v.sampleRate)
        }
        set {
            let was=isPlaying
            version+=1
            node.stop()
            base=max(0,min(newValue,max(0,duration-0.01)))
            schedule()
            if was{_ = play()}
        }
    }
    init(_ url:URL)throws{
        file=try AVAudioFile(forReading:url)
        guard file.length>0,file.length<=Int64(UInt32.max),file.processingFormat.channelCount<=2 else{throw Message("Format audio incompatible.")}
        engine.attach(node);engine.attach(eq);engine.attach(tempo)
        engine.connect(node,to:tempo,format:file.processingFormat)
        engine.connect(tempo,to:eq,format:file.processingFormat)
        engine.connect(eq,to:engine.mainMixerNode,format:file.processingFormat)
        for i in 0...2 {
            let band=eq.bands[i]
            band.filterType=[AVAudioUnitEQFilterType.lowShelf,.parametric,.highShelf][i]
            band.frequency=min([110,1200,6500][i],Float(file.processingFormat.sampleRate)*0.43)
            band.bandwidth=1.7;band.bypass=false
        }
        engine.prepare();try engine.start();schedule()
    }
    private var low:Float=0
    func mix(_ cut:Double,_ rate:Double=1){
        eq.bands[0].gain=low-Float(cut)
        tempo.rate=Float(rate)
    }
    func configure(_ gains:[Double],level:Double){
        low=Float(gains[0])
        for i in 0...2{eq.bands[i].gain=Float(gains[i])}
        eq.globalGain=Float(max(-40,20*log10(max(level,0.01))-max(0,gains.max() ?? 0)))
    }
    private func schedule(){
        let token=version
        let first=AVAudioFramePosition(base*file.processingFormat.sampleRate)
        node.scheduleSegment(file,startingFrame:first,frameCount:AVAudioFrameCount(file.length-first),at:nil,completionCallbackType:.dataPlayedBack){[weak self] _ in
            DispatchQueue.main.async{if let self,self.version==token{self.finished?()}}
        }
    }
    func play()->Bool{
        do{if !engine.isRunning{try engine.start()};node.play();return node.isPlaying}catch{return false}
    }
    func pause(){node.pause()}
    func stop(){version+=1;node.stop();engine.stop()}
    deinit{stop()}
}

struct Journal:Codable{
    var seconds=[String:Int](),counts=[String:Int](),analysis=[String:SoundPrint]()
    var eq=[0.0,0.0,0.0]
    var normalize=true
    var last="",offset=0.0
    static func read()->Journal{
        guard let data=UserDefaults.standard.data(forKey:"studio4"),
              let j=try? JSONDecoder().decode(Journal.self,from:data),j.eq.count==3 else{return Journal()}
        return j
    }
    func save(){
        if let data=try? JSONEncoder().encode(self){UserDefaults.standard.set(data,forKey:"studio4")}
    }
}
extension Library{
    struct DJRequest:Encodable {let db:CollectionDB;let stats:[String:Int];let recent:[String];let analysis:[String:SoundPrint]}
    func dj()->[Song]{
        let r=DJRequest(db:db,stats:player.log.counts,recent:player.recent,analysis:player.log.analysis)
        let ids:[String]=(try? rules.call("personalDJ",r)) ?? []
        return ids.compactMap{song($0)}
    }
    func similar()->[Song]{
        let groups:[[String]]=(try? rules.call("duplicateGroups",db)) ?? []
        return groups.flatMap{$0}.compactMap{song($0)}
    }
}
struct StudioButton:View{
    @EnvironmentObject var p:Player
    @EnvironmentObject var lib:Library
    var body:some View{
        if let song=lib.song(p.log.last),song.file != nil,p.log.offset>1,p.current==nil {
            Button{p.restart(song,library:lib.available)}label:{
                Label("Reprendre · "+song.display+" · "+clock(p.log.offset),systemImage:"play.circle.fill").lineLimit(1)
            }
        }
        NavigationLink{StudioPanel()}label:{Label("Studio · Son et vibrations",systemImage:"slider.horizontal.3")}
    }
}
struct StudioPanel:View{
    @EnvironmentObject var p:Player
    @EnvironmentObject var lib:Library
    @State var large=false
    @State var clear=false
    var leaders:[String] {
        var ranks=[String:Int]()
        for (id,s) in p.log.seconds{if let t=lib.song(id){ranks[t.artist.isEmpty ? "Artiste inconnu":t.artist,default:0]+=s}}
        return ranks.sorted{$0.value>$1.value}.prefix(5).map{$0.key+" · "+clock(Double($0.value))}
    }
    var body:some View{
        List{
            Section{
                Button{p.play(lib.dj())}label:{Label("DJ personnel",systemImage:"sparkles")}.disabled(lib.available.isEmpty)
                Button{large=true}label:{Label("Mode voiture · Grandes commandes",systemImage:"car.fill")}
                NavigationLink{Lyrics()}label:{Label("Karaoké · Paroles",systemImage:"music.mic")}
            }footer:{Text("Le DJ tient compte de tes favoris, de tes écoutes et des analyses disponibles.")}
            if #available(iOS 17.0, *) { Section { StandByControls() } }
            Section { TouchControls(touch: p.touch) }
            StudioExtras()
            Section("Son des fichiers locaux"){
                SoundPresets()
                ForEach(0..<3,id:\.self){i in
                    HStack{
                        Text(["Basses","Voix","Aigus"][i]).frame(width:64,alignment:.leading)
                        Slider(value:Binding(get:{p.log.eq[i]},set:{p.log.eq[i]=$0;p.applySound()}),in:-9...9,step:1)
                        Text("\(Int(p.log.eq[i])) dB").font(.caption.monospacedDigit()).frame(width:44)
                    }
                }
                Button("Réinitialiser"){p.log.eq=[0,0,0];p.applySound()}
                Toggle("Équilibrer les volumes",isOn:Binding(get:{p.log.normalize},set:{p.log.normalize=$0;p.applySound()}))
                if let t=p.current,let a=p.log.analysis[t.id]{
                    Text([a.bpm>0 ? "\(Int(a.bpm)) BPM":"",a.keyName].filter{!$0.isEmpty}.joined(separator:" · ")).foregroundStyle(.secondary)
                }
                MixSwitch()
            }
            LyricsPreferences()
            Section("Sommeil"){
                if let d=p.sleepUntil {Text("Arrêt à "+d.formatted(date:.omitted,time:.shortened));Button("Annuler l’arrêt"){p.sleep(0)}}
                HStack{ForEach([15,30,60],id:\.self){m in Button("\(m) min"){p.sleep(m)}.frame(maxWidth:.infinity)}}.buttonStyle(.borderless)
            }
            Section("Mes écoutes locales"){
                Text("\(p.log.counts.values.reduce(0,+)) lectures · "+clock(Double(p.log.seconds.values.reduce(0,+))))
                ForEach(leaders,id:\.self){s in Text(s).foregroundStyle(.secondary)}
                NavigationLink("Historique"){History()}
                Button("Effacer mes statistiques et l’historique",role:.destructive){clear=true}
            }
            Section("Bibliothèque"){
                NavigationLink("Vérifier les doublons"){ReviewCopies()}
                NavigationLink("Synchroniser depuis le PC"){PCView()}
            }
        }.navigationTitle("Studio")
        .confirmationDialog("Effacer les écoutes sur cet appareil ?",isPresented:$clear){
            Button("Effacer",role:.destructive){p.clearLog()}
        }
        .fullScreenCover(isPresented:$large){LargePlayer()}
    }
}
struct ReviewCopies:View{
    @EnvironmentObject var lib:Library
    var body:some View{
        let items=lib.similar()
        List{
            Text("Les fichiers identiques sont dédupliqués à l’import. Compare les enregistrements de même titre et artiste. Aucun fichier ne sera effacé.").foregroundStyle(.secondary)
            if items.isEmpty{Text("Aucun doublon probable.")}
            ForEach(items){t in Button{lib.player.play([t])}label:{
                VStack(alignment:.leading){Text(t.display);Text(t.artist+" · "+clock(t.duration)+" · "+String(t.id.prefix(8))).font(.caption)}
            }}
        }.navigationTitle("Doublons possibles")
    }
}
struct LargePlayer:View{
    @EnvironmentObject var lib:Library
    @EnvironmentObject var p:Player
    @Environment(\.dismiss) var dismiss
    @StateObject private var mic=ShortCapture()
    @Environment(\.scenePhase) var scenePhase
    @AppStorage("voice.language") var language="fr-FR"
    var body:some View{
        GeometryReader{frame in
          VStack(spacing:12){
            HStack{
                Picker("Langue",selection:$language){Text("Français").tag("fr-FR");Text("Italiano").tag("it-IT")}
                Spacer();Button("Fermer"){dismiss()}
            }
            Spacer(minLength:0)
            if let song=p.current,frame.size.height>500{Art(t:song,size:min(278,frame.size.height*0.35))}
            Text(p.current?.display ?? "Auralis").font(.largeTitle.bold()).lineLimit(2)
            Text(p.current?.artist ?? "").font(.title2).foregroundStyle(.secondary)
            HStack(spacing:32){
                Button{p.previous()}label:{Image(systemName:"backward.end.fill")}
                Button{if p.current==nil{p.play(lib.dj())}else{p.toggle()}}label:{Image(systemName:p.playing ? "pause.circle.fill":"play.circle.fill").font(.system(size:72))}
                Button{p.next()}label:{Image(systemName:"forward.end.fill")}
            }.font(.largeTitle)
            Button{mic.listen(lib,voice:true,language:language)}label:{
                Label(mic.busy ? mic.note:"Commande vocale",systemImage:"mic.fill")
                    .font(.headline).frame(maxWidth:.infinity).padding(.vertical,8)
            }.buttonStyle(.borderedProminent).disabled(mic.busy)
            if !mic.busy{Text(mic.note.isEmpty ? "Lecture · Pause · Suivant · Précédent · Favori":mic.note).font(.footnote).foregroundStyle(.secondary)}
            Spacer(minLength:0)
          }.padding(.horizontal,20).padding(.vertical,8).frame(width:frame.size.width,height:frame.size.height)
        }.background(ink.ignoresSafeArea()).onChange(of:scenePhase){newPhase in if newPhase == .background{mic.cancel()}}.onDisappear{mic.cancel()}
    }
}
