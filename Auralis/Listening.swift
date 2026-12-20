import SwiftUI
import AVKit
import UniformTypeIdentifiers

func clock(_ s:Double)->String{let n=Int(max(0,min(s,864000)));return String(format:"%d:%02d",n/60,n%60)}
struct MiniPlayer:View{
    @EnvironmentObject var p:Player
    @Binding var full: Bool
    var body:some View {
        Group {
            if let t=p.current{
                VStack(spacing:4){
                    ProgressView(value:min(p.elapsed,max(1,p.duration)),total:max(1,p.duration))
                    HStack(spacing:16){
                        Button{full=true}label:{
                            HStack{
                                Art(t:t)
                                VStack(alignment:.leading,spacing:3){
                                    Text(t.display).font(.subheadline.bold()).lineLimit(1)
                                    Text(t.artist.isEmpty ? "Ouvrir le lecteur":t.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength:0)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Button{p.toggle()}label:{Image(systemName:p.playing ? "pause.fill":"play.fill").frame(width:36,height:44)}.accessibilityLabel("Lecture ou pause")
                        Button{p.next()}label:{Image(systemName:"forward.end.fill").frame(width:36,height:44)}.accessibilityLabel("Suivant")
                    }.font(.title3).padding(.horizontal,15).padding(.bottom,6)
                }.background(.thinMaterial)
            }else{Color.clear.frame(height:0)}
        }.sheet(isPresented:$full){NowPlaying().presentationDragIndicator(.visible)}
        .alert("Lecture",isPresented:Binding(get:{p.issue != nil && !full},set:{if !$0{p.issue=nil}})){Button("OK"){p.issue=nil}}message:{Text(p.issue ?? "")}
    }
}
struct RoutePicker:UIViewRepresentable{
    func makeUIView(context:Context)->AVRoutePickerView{
        let picker=AVRoutePickerView();picker.tintColor = .white;picker.activeTintColor = .systemMint;return picker
    }
    func updateUIView(_ uiView:AVRoutePickerView,context:Context){}
}
struct NowPlaying:View{
    @EnvironmentObject var p:Player
    @EnvironmentObject var lib:Library
    @Environment(\.dismiss) var dismiss
    @State private var bigLyrics = false
    var body:some View{
        NavigationStack{
            ScrollView{
                if let t=p.current{
                    VStack(spacing:18){
                        Art(t:t,size:240).shadow(color:mint.opacity(0.13),radius:28)
                        HStack{
                            VStack(alignment:.leading,spacing:4){
                                Text(t.display).font(.title2.bold()).lineLimit(2)
                                Text(t.artist).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button{lib.heart(t)}label:{Image(systemName:(lib.song(t.id) ?? t).favorite ? "heart.fill":"heart").font(.title2)}.accessibilityLabel("Favori")
                        }
                        VStack(spacing:0){
                            Slider(value:Binding(get:{min(p.elapsed,max(1,p.duration))},set:{p.seek($0)}),in:0...max(p.duration,1))
                            HStack{Text(clock(p.elapsed));Spacer();Text(clock(p.duration))}.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        HStack{
                            Button{p.shuffleRest()}label:{Image(systemName:"shuffle")}.accessibilityLabel("Mélanger la suite")
                            Spacer()
                            Button{p.previous()}label:{Image(systemName:"backward.end.fill").font(.title2)}.accessibilityLabel("Précédent")
                            Spacer()
                            Button{p.toggle()}label:{Image(systemName:p.playing ? "pause.circle.fill":"play.circle.fill").font(.system(size:62))}.accessibilityLabel("Lecture ou pause")
                            Spacer()
                            Button{p.next()}label:{Image(systemName:"forward.end.fill").font(.title2)}.accessibilityLabel("Suivant")
                            Spacer()
                            Button{p.repeatMode=(p.repeatMode+1)%3}label:{Image(systemName:p.repeatMode==2 ? "repeat.1":"repeat").foregroundStyle(p.repeatMode>0 ? mint:Color.gray)}.accessibilityLabel("Répéter")
                        }
                        HStack{
                            NavigationLink{Lyrics()}label:{Label("Paroles",systemImage:"text.quote")}
                            Spacer();RoutePicker().frame(width:44,height:44);Spacer()
                            NavigationLink{QueueView()}label:{Label("File",systemImage:"list.bullet")}
                        }
                        Button { bigLyrics = true } label: {
                            Label("Paroles en grand", systemImage: "rectangle.expand.vertical")
                                .frame(maxWidth: .infinity, minHeight: 34)
                        }.buttonStyle(.bordered)
                        if t.file != nil {
                            if #available(iOS 17.0, *) {
                                StandByControls().padding(14)
                                    .background(Color.indigo.opacity(0.13), in: RoundedRectangle(cornerRadius: 18))
                            }
                            TouchControls(touch: p.touch).padding(14)
                                .background(mint.opacity(0.075), in: RoundedRectangle(cornerRadius: 18))
                        }
                        Divider()
                        NavigationLink{StudioPanel()}label:{Label("Son et minuterie",systemImage:"slider.horizontal.3")}
                        HStack{MixSwitch();if p.bpm>0{Text("\(Int(min(p.bpm,999))) BPM").font(.caption.monospacedDigit()).foregroundStyle(.secondary)}}
                        if let issue=p.issue{Text(issue).foregroundStyle(.orange).font(.caption)}
                    }.padding(24)
                }
            }.background(LinearGradient(colors:[mint.opacity(0.09),ink],startPoint:.top,endPoint:.bottom))
            .fullScreenCover(isPresented: $bigLyrics) { ConsoleLyrics() }
            .navigationTitle("En écoute").navigationBarTitleDisplayMode(.inline).toolbar{Button("Fermer"){dismiss()}}
        }
    }
}
struct QueueView:View{
    @EnvironmentObject var p:Player
    @EnvironmentObject var lib:Library
    var body:some View{
        List{
            Section{
                MixSwitch()
                if lib.db.automix,p.current?.file != nil,let i=p.upcoming,p.queue[i].file != nil,p.repeatMode != 2{
                    Button("Écouter le prochain fondu"){
                        p.seek(max(0,p.duration-p.maxFade-3));p.resume()
                    }
                }
                Button("Mélanger la suite"){p.shuffleRest()}
            }
            if let t=p.current{Section("En cours"){Text(t.display)}}
            Section("À suivre"){
                let rest=Array(p.queue.dropFirst(p.position+1))
                ForEach(rest.indices,id:\.self){i in
                    Button{p.select(p.position+1+i)}label:{
                        HStack{Art(t:rest[i]);VStack(alignment:.leading){Text(rest[i].display);Text(rest[i].artist).font(.caption).foregroundStyle(.secondary)}}
                    }
                }.onDelete{offsets in
                    var copy=rest;copy.remove(atOffsets:offsets);p.queue=Array(p.queue.prefix(p.position+1))+copy
                }.onMove{from,to in
                    var copy=rest;copy.move(fromOffsets:from,toOffset:to);p.queue=Array(p.queue.prefix(p.position+1))+copy
                }
            }
        }.navigationTitle("File d’écoute").toolbar{EditButton()}
    }
}
struct Lyrics:View{
    @EnvironmentObject var lib:Library
    @EnvironmentObject var p:Player
    @State var lines=[Line]()
    @ObservedObject var words=OfflineLyrics.shared
    @State var picking=false
    @State var target=""
    var active: Int? { SyncedText.active(lines, at: p.elapsed) }
    var body:some View{
        ScrollViewReader{proxy in
            ScrollView{
                VStack(alignment:.leading,spacing:16){
                    if let song=p.current{
                        Text(song.display).font(.title2.bold())
                        if lines.isEmpty{
                            Text(words.note(song)).foregroundStyle(.secondary)
                            Button("Rechercher sur LRCLIB"){words.enqueue(lib.song(song.id) ?? song,manual:true)}
                            Text("Envoie le titre et l’artiste à LRCLIB.").font(.caption).foregroundStyle(.secondary)
                        }else{
                            Label((lib.song(song.id)?.lyrics?.isEmpty == false ? "Paroles locales":"LRCLIB · Hors ligne") + (lines.contains{$0.time != nil} ? " · Synchronisées":" · Texte"),systemImage:"checkmark.circle.fill").font(.caption).foregroundStyle(mint)
                        }
                        Button("Importer un fichier .lrc"){target=song.id;picking=true}
                        ForEach(lines){l in
                            Text(l.text.isEmpty ? "♪" : l.text).font(.title3.bold()).foregroundStyle(active==l.id ? mint:Color.white.opacity(l.time==nil ? 0.9:0.6))
                                .id(l.id).onTapGesture{if let t=l.time{p.seek(t)}}
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding()
            }.onChange(of:active){id in if let id{withAnimation{proxy.scrollTo(id,anchor:.center)}}}
        }.onAppear{reload()}.onChange(of:words.revision){_ in reload()}.onChange(of:p.current?.id){_ in reload()}.navigationTitle("Paroles")
        .fileImporter(isPresented:$picking,allowedContentTypes:[.data]){res in
            do{
                let url=try res.get()
                let ok=url.startAccessingSecurityScopedResource()
                defer{if ok{url.stopAccessingSecurityScopedResource()}}
                guard let index=lib.index[target],let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size<250000 else{throw Message("Fichier trop grand.")}
                let text=try String(contentsOf:url,encoding:.utf8)
                guard parse(text).contains(where:{$0.time != nil}) else{throw Message("Fichier LRC sans repères de temps.")}
                lib.db.tracks[index].lyrics=text;lib.save(false);reload()
                if #available(iOS 17.0, *) { ListeningSession.shared.invalidateText() }
            }catch{lib.notice=error.localizedDescription}
        }
    }
    func reload(){lines=parse(p.current.map{words.text(lib.song($0.id) ?? $0)} ?? "")}
    func parse(_ raw: String) -> [Line] { SyncedText.parse(raw) }
}
