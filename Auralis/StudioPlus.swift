import SwiftUI
import Foundation
import CoreImage
import AVFoundation
import JavaScriptCore
import Speech

func colorFor(_ t:Song?,_ mode:Int)->Color{
    if mode==1{return mint}
    if mode==2{return Color(red:1,green:0.72,blue:0.39)}
    if mode==3{return Color(red:0.77,green:0.68,blue:1)}
    guard let name=t?.cover,let image=UIImage(contentsOfFile:Library.storage.appendingPathComponent(name).path),
          let input=CIImage(image:image),
          let f=CIFilter(name:"CIAreaAverage",parameters:[kCIInputImageKey:input,kCIInputExtentKey:CIVector(cgRect:input.extent)]),
          let output=f.outputImage else{return mint}
    var pixel=[UInt8](repeating:0,count:4)
    CIContext().render(output,toBitmap:&pixel,rowBytes:4,bounds:CGRect(x:0,y:0,width:1,height:1),format:.RGBA8,colorSpace:CGColorSpaceCreateDeviceRGB())
    let c=UIColor(red:CGFloat(pixel[0])/255,green:CGFloat(pixel[1])/255,blue:CGFloat(pixel[2])/255,alpha:1)
    var h:CGFloat=0,s:CGFloat=0,b:CGFloat=0,a:CGFloat=0
    c.getHue(&h,saturation:&s,brightness:&b,alpha:&a)
    return s<0.06 ? mint:Color(hue:Double(h),saturation:0.48,brightness:1)
}
struct AuralisTint:ViewModifier {
    @EnvironmentObject var p:Player
    @AppStorage("auralis.theme") var mode=0
    @State var color=mint
    func body(content:Content)->some View{
        content.tint(color).onAppear{color=colorFor(p.current,mode)}
            .onChange(of:p.current?.id){_ in color=colorFor(p.current,mode)}
            .onChange(of:mode){_ in color=colorFor(p.current,mode)}
    }
}

struct SoundPresets:View{
    @EnvironmentObject var p:Player
    @AppStorage("auralis.myEQ") var mine=""
    var personal:[Double]{mine.split(separator:",").compactMap{Double($0)}}
    func apply(_ gains:[Double]){
        if gains.count==3 && gains.allSatisfy({(-9...9).contains($0)}){p.log.eq=gains;p.applySound()}
    }
    var body:some View {
        Menu{
            Button("Basses profondes"){apply([6,-1,2])}
            Button("Voix claires"){apply([-3,5,2])}
            Button("Concert"){apply([3,1,4])}
            Button("Douceur"){apply([2,0,-3])}
            if personal.count==3{Button("Ma courbe"){apply(personal)}}
            Button("Mémoriser mes réglages"){mine=p.log.eq.map{String($0)}.joined(separator:",")}
        }label:{Label("Préréglages et ma courbe",systemImage:"waveform")}
    }
}
struct PrepareLyrics:View{
    let items:[Song]
    @ObservedObject var words=OfflineLyrics.shared
    @State var confirm=false
    var body:some View{
        if words.preparing{Button("Arrêter la préparation"){words.stopBatch()}}
        else{
            Button{confirm=true}label:{Label("Préparer les paroles hors ligne",systemImage:"arrow.down.circle")}
                .disabled(!items.contains{$0.file != nil})
                .confirmationDialog("Chercher les paroles manquantes de cette sélection sur LRCLIB ? Seuls les titres et les artistes sont transmis. Garde Auralis ouvert.",isPresented:$confirm,titleVisibility:.visible){
                    Button("Préparer"){words.prepare(items)}
                }
        }
        if !words.batch.isEmpty{Text(words.batch).font(.footnote)}
    }
}
struct LocalWords:View{
    @EnvironmentObject var lib:Library
    @State var query=""
    @State var results=[Song]()
    @State var busy=false
    @State var done=false
    func search()async{
        busy=true;done=false;results=[]
        let q=query.trimmingCharacters(in:.whitespacesAndNewlines)
        defer{busy=false}
        guard q.count>=2 else{return}
        for (i,t) in lib.available.enumerated(){
            if i%20==0{await Task.yield()}
            if Task.isCancelled{return}
            let lines=OfflineLyrics.shared.text(t).replacingOccurrences(of:#"\[[^\]\n]{1,32}\]"#,with:"",options:.regularExpression)
            if lines.localizedStandardContains(q){results.append(t)}
        }
        done=true
    }
    var body:some View{
        List{
            Section{
                TextField("Quelques mots du refrain",text:$query).onSubmit{Task{await search()}}
                Button("Chercher sur cet iPhone"){Task{await search()}}.disabled(busy || query.count<2)
                if busy{ProgressView()}
                if done && results.isEmpty{Text("Aucun résultat dans les paroles enregistrées.")}
            }footer:{Text("La recherche inclut les fichiers LRC, les paroles des MP3 et celles de LRCLIB déjà enregistrées.")}
            ForEach(results){t in SongRow(t:t,items:results)}
        }.navigationTitle("Paroles")
    }
}
struct StudioExtras:View{
    @AppStorage("auralis.theme") var theme=0
    @State var version=""
    @State var newer=false
    @State var checking=false
    var body:some View{
        Section("Découvrir"){
            NavigationLink{ListenAround()}label:{Label("Reconnaître une musique",systemImage:"waveform.circle")}
            NavigationLink{LocalWords()}label:{Label("Chercher par les paroles",systemImage:"text.magnifyingglass")}
            NavigationLink{PCView()}label:{Label("Télécommande et reprise PC",systemImage:"desktopcomputer")}
        }
        Section("Apparence et mises à jour"){
            Picker("Couleurs",selection:$theme){
                Text("Pochette").tag(0);Text("Menthe").tag(1);Text("Ambre").tag(2);Text("Lavande").tag(3)
            }
            Button("Vérifier les mises à jour · 5.0.0"){Task{await check()}}.disabled(checking)
            if !version.isEmpty{Text(version).font(.footnote)}
            if newer{Link("Voir la nouvelle version",destination:URL(string:"https://github.com/nicolas2638/auralis-ios/actions?query=branch%3Aauralis-5")!)}
        }
    }
    struct Release:Decodable{let version:String;let build:Int}
    func check()async{
        checking=true;version="Vérification…";newer=false
        defer{checking=false}
        do{
            let url=URL(string:"https://raw.githubusercontent.com/nicolas2638/auralis-ios/auralis-5/version.json")!
            let (data,r)=try await URLSession.shared.data(for:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12))
            guard (r as? HTTPURLResponse)?.statusCode==200,data.count<2048 else{throw URLError(.badServerResponse)}
            let release=try JSONDecoder().decode(Release.self,from:data)
            newer=release.build>500
            version=newer ? "Version \(release.version) disponible. Signature requise.":"Auralis est à jour."
        }catch{version="Impossible de joindre GitHub. Réessaie avec Internet."}
    }
}
struct PCPlayback:Codable {
    var id="",title="",artist="",position=0.0,playing=false
    var cmd:String?
}
extension Computer {
    func control(_ body:PCPlayback?=nil)async throws->PCPlayback{
        var q=request("control")
        q.timeoutInterval=8
        if let body{
            q.httpMethod="POST"
            q.httpBody=try JSONEncoder().encode(body)
            q.setValue("application/json",forHTTPHeaderField:"Content-Type")
            let (_,r)=try await client.data(for:q)
            try verify(r)
            try await Task.sleep(nanoseconds:450000000)
            return try await control()
        }
        let (data,r)=try await client.data(for:q)
        try verify(r)
        guard data.count<8192 else{throw Message("Réponse du PC trop longue.")}
        return try JSONDecoder().decode(PCPlayback.self,from:data)
    }
}
struct RemoteSection:View{
    let pc:Computer
    @EnvironmentObject var lib:Library
    @EnvironmentObject var p:Player
    @State var state=PCPlayback()
    @State var status=""
    @State var busy=false
    var body:some View{
        Section("Télécommande PC"){
            Text(state.title.isEmpty ? "Aucune lecture sur le PC":state.title+" · "+clock(state.position))
            HStack{
                Button{run("prev")}label:{Image(systemName:"backward.end.fill")}
                Spacer()
                Button{run("toggle")}label:{Image(systemName:state.playing ? "pause.fill":"play.fill")}
                Spacer()
                Button{run("next")}label:{Image(systemName:"forward.end.fill")}
            }.buttonStyle(.borderless).font(.title2).padding(.vertical,8).disabled(busy)
            Button("Continuer sur cet iPhone"){run("take")}.disabled(state.id.isEmpty||busy)
            Button("Continuer sur le PC"){run("handoff")}.disabled(busy || p.current?.file==nil)
            Button("Actualiser"){run("read")}.disabled(busy)
            if !status.isEmpty{Text(status).font(.footnote)}
        }.task(id:pc.host){run("read")}
    }
    func run(_ cmd:String){
        guard !busy else{return}
        busy=true;status=""
        Task{
            defer{busy=false}
            do{
                if cmd=="take"{
                    let snapshot=try await pc.control()
                    guard let song=lib.song(snapshot.id),song.file != nil else{throw Message("Copie d’abord ce morceau depuis le PC.")}
                    p.play(lib.available,from:song)
                    guard p.current?.id==snapshot.id,p.playing else{throw Message("Lecture impossible.")}
                    p.seek(snapshot.position)
                    state=try await pc.control(PCPlayback(id:snapshot.id,cmd:"pause"))
                }else if cmd=="handoff",let song=p.current{
                    let snapshot=try await pc.control(PCPlayback(id:song.id,position:p.elapsed,cmd:cmd))
                    state=snapshot
                    if snapshot.id==song.id && snapshot.playing && p.current?.id==song.id{p.pause()}
                    else{status="Lecture non confirmée. Vérifie que le même MP3 est sur le PC."}
                }else if cmd=="read"{state=try await pc.control()}
                else{state=try await pc.control(PCPlayback(cmd:cmd))}
            }catch{status=error.localizedDescription}
        }
    }
}
