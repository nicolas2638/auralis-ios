import SwiftUI
import Foundation
import Security
import VisionKit
import AVFoundation

struct Entry:Decodable {
    let ID:Int,Name:String,Group:String,Size:Int64,Hash:String
}
final class Computer:NSObject,URLSessionDelegate,URLSessionTaskDelegate,@unchecked Sendable{
    let base:URL,pin:String,token:String
    private lazy var client:URLSession={
        let config=URLSessionConfiguration.ephemeral
        config.urlCache=nil;config.httpCookieStorage=nil;config.urlCredentialStorage=nil
        config.timeoutIntervalForRequest=65;config.timeoutIntervalForResource=320
        config.allowsCellularAccess=false
        return URLSession(configuration:config,delegate:self,delegateQueue:nil)
    }()
    init(code:String)throws{
        let error=Message("Ce QR code n’est pas celui d’Auralis PC.")
        guard let c=URLComponents(string:code),c.scheme=="auralis",c.host=="pair" else{throw error}
        func value(_ k:String)->String{c.queryItems?.first{$0.name==k}?.value ?? ""}
        let host=value("host")
        let parts=host.split(separator:":")
        guard parts.count==2,let port=UInt16(parts[1]),port>0,host.allSatisfy({"0123456789.:".contains($0)}) else{throw error}
        let octets=parts[0].split(separator:".",omittingEmptySubsequences:false)
        let ip=octets.compactMap{UInt8($0)}
        guard ip.count==4,ip.map({String($0)}).joined(separator:".")==String(parts[0]),ip[0]==10 || (ip[0]==192&&ip[1]==168) || (ip[0]==172&&(16...31).contains(ip[1])),
              let url=URL(string:"https://"+host),[value("pin"),value("token")].allSatisfy({$0.count==64 && $0.allSatisfy{$0.isHexDigit}}) else{throw error}
        base=url;pin=value("pin");token=value("token")
        super.init()
    }
    func urlSession(_ session:URLSession,didReceive challenge:URLAuthenticationChallenge,completionHandler:@escaping(URLSession.AuthChallengeDisposition,URLCredential?)->Void){
        let s=challenge.protectionSpace
        guard s.authenticationMethod==NSURLAuthenticationMethodServerTrust,s.host==base.host,s.port==base.port,
              let trust=s.serverTrust,let cert=SecTrustGetCertificateAtIndex(trust,0),(SecCertificateCopyData(cert) as Data).hexDigest==pin
        else{completionHandler(.cancelAuthenticationChallenge,nil);return}
        completionHandler(.useCredential,URLCredential(trust:trust))
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void){completionHandler(nil)}
    func request(_ s:String)->URLRequest{
        var q=URLRequest(url:base.appendingPathComponent(s))
        q.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
        return q
    }
    func verify(_ r:URLResponse)throws{
        guard (r as? HTTPURLResponse)?.statusCode==200 else{throw Message("Reconnexion au PC nécessaire, ou service indisponible.")}
    }
    func list() async throws->[Entry]{
        let (data,r)=try await client.data(for:request("list"));try verify(r)
        return try JSONDecoder().decode([Entry].self,from:data)
    }
    func exports() async throws->[String]{
        let (data,r)=try await client.data(for:request("exports"));try verify(r)
        return try JSONDecoder().decode([String].self,from:data).filter{["state.json","custom-playlists.json"].contains($0)}
    }
    func readExport(_ name:String) async throws->String {
        guard ["state.json","custom-playlists.json"].contains(name) else{throw Message("Export inconnu.")}
        let (data,r)=try await client.data(for:request("exports/"+name));try verify(r)
        guard data.count<=32*1024*1024,let text=String(data:data,encoding:.utf8) else{throw Message("Export illisible.")}
        return text
    }
    func copy(_ e:Entry) async throws->Song{
        let (url,r)=try await client.download(for:request("file/\(e.ID)"))
        defer{try? FileManager.default.removeItem(at:url)}
        try verify(r)
        return try FileImport.scan(url,name:e.Name,group:e.Group.isEmpty ? nil:e.Group,expected:e.Hash)
    }
    func sendLists(_ data:Data)async throws{
        var q=request("share");q.httpMethod="POST";q.httpBody=data
        let (_,response)=try await client.data(for:q);try verify(response)
    }
    func ask(_ prompt:String)async throws->String{
        var q=request("mix");q.httpMethod="POST";q.httpBody=Data(prompt.utf8)
        let (data,r)=try await client.data(for:q);try verify(r)
        return String(decoding:data,as:UTF8.self)
    }
    func close(){client.invalidateAndCancel()}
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
extension Library{
    func connect(_ code:String){
        guard !busy else{return}
        status="Connexion au PC…"
        Task{
            defer {status=""}
            do{
                let link=try Computer(code:code)
                do{
                    let entries=try await link.list()
                    pc?.close();pc=link;remote=entries;exportNames=(try? await link.exports()) ?? []
                }catch{link.close();throw error}
            }catch{notice="Vérifie le Wi-Fi et l’autorisation Réseau local, puis scanne à nouveau le QR code.\n"+error.localizedDescription}
        }
    }
    func importPCLists(){
        guard let pc,!busy else{return}
        status="Import des playlists…";stop=false
        Task{
            defer{status="";refresh()}
            var errors=0,last=""
            for name in exportNames{
                if stop{break}
                do{let json=try await pc.readExport(name);try merge([],[json])}
                catch{errors+=1;last=error.localizedDescription}
            }
            report(errors,last)
        }
    }
    func transfer(_ files:[Entry],lists:Bool=false){
        guard let pc,!busy else{return}
        status="Préparation…";stop=false
        UIApplication.shared.isIdleTimerDisabled=true
        Task{
            defer{status="";refresh();UIApplication.shared.isIdleTimerDisabled=false}
            var batch=[Song](),errors=0,last=""
            if lists {
                for name in exportNames{
                    do{let text=try await pc.readExport(name);try merge([],[text])}
                    catch{errors+=1;last=error.localizedDescription}
                }
            }
            for (i,e) in files.enumerated(){
                if stop{break}
                status="PC · \(i+1) / \(files.count) · \(e.Name)"
                do{
                    if var t=song(e.Hash),t.file != nil{
                        t.group=e.Group.isEmpty ? nil:e.Group
                        batch.append(t)
                    }else{batch.append(try await pc.copy(e))}
                    if batch.count>=40{try merge(batch);batch=[]}
                }catch{
                    errors+=1;last=error.localizedDescription
                    if error is URLError || errors>=10 {break}
                }
            }
            do{if !batch.isEmpty{try merge(batch)}}catch{errors+=1;last=error.localizedDescription}
            report(errors,last)
        }
    }
}
struct QRReader:UIViewControllerRepresentable {
    let receive:(String)->Void
    class Delegate:NSObject,DataScannerViewControllerDelegate{
        var use:((String)->Void)?
        func dataScanner(_ dataScanner:DataScannerViewController,didAdd addedItems:[RecognizedItem],allItems:[RecognizedItem]){
            for item in addedItems{
                if case .barcode(let b)=item,let code=b.payloadStringValue,code.hasPrefix("auralis://pair?"){
                    dataScanner.stopScanning();use?(code);use=nil;return
                }
            }
        }
    }
    func makeCoordinator()->Delegate{let d=Delegate();d.use=receive;return d}
    func makeUIViewController(context:Context)->DataScannerViewController{
        let vc=DataScannerViewController(recognizedDataTypes:[.barcode(symbologies:[.qr])],qualityLevel:.balanced,recognizesMultipleItems:false)
        vc.delegate=context.coordinator
        DispatchQueue.main.async{try? vc.startScanning()}
        return vc
    }
    func updateUIViewController(_ controller:DataScannerViewController,context:Context){}
}
struct PCView:View {
    @EnvironmentObject var lib:Library
    @State var scanning=false
    @State var selected=Set<String>()
    var folders:[String]{Array(Set(lib.remote.map{$0.Group})).sorted()}
    var files:[Entry]{lib.remote.filter{selected.isEmpty||selected.contains($0.Group)}}
    var body:some View {
        List {
            Section{
                Text("1. Dans Auralis sur Windows, ouvre Studio puis Partager en Wi-Fi. Connecte ton iPhone au même réseau.")
                Text("2. Scanne le QR code puis laisse Auralis ouvert pendant la copie.")
                Button{Task{
                    let allowed=await AVCaptureDevice.requestAccess(for:.video)
                    if allowed && DataScannerViewController.isSupported && DataScannerViewController.isAvailable {scanning=true}
                    else {lib.notice="Autorise la caméra dans Réglages ou importe les MP3 depuis Fichiers."}
                }}label:{Label("Scanner le QR code",systemImage:"qrcode.viewfinder")}.disabled(lib.busy)
            }header:{Text("Transfert Wi-Fi")}
            if let paired=lib.pc{
                RemoteSection(pc:paired)
                if !lib.exportNames.isEmpty{
                    Section("Playlists et favoris"){
                        Text(lib.exportNames.joined(separator:" · ")).font(.caption)
                        Button("Importer mes listes depuis le PC"){lib.importPCLists()}.disabled(lib.busy)
                    }
                }else{Text("Relance le partage sur le PC après avoir modifié tes listes.").font(.footnote).foregroundStyle(.secondary)}
                Section{
                    let n=files.filter{lib.song($0.Hash)?.file==nil}
                    let size=n.reduce(Int64(0)){$0+$1.Size}
                    Text("\(n.count) nouveaux titres · "+ByteCountFormatter.string(fromByteCount:size,countStyle:.file))
                    Button("Synchroniser la musique et les listes"){lib.transfer(files,lists:true)}.disabled(lib.busy)
                    Button(selected.isEmpty ? "Copier toute la musique" : "Copier les dossiers choisis"){lib.transfer(files)}.disabled(lib.busy || files.isEmpty)
                    Button("Proposer mes listes au PC"){
                        guard let pc=lib.pc,let url=Preferences.exportURLFrom(lib),let data=try? Data(contentsOf:url) else{return}
                        Task{
                            do{try await pc.sendLists(data);lib.notice="Confirme la réception sur le PC."}
                            catch{lib.notice="Impossible d’envoyer les listes. Vérifie le partage du PC."}
                        }
                    }.disabled(lib.busy)
                    Button("Déconnecter",role:.destructive){lib.pc?.close();lib.pc=nil;lib.remote=[];selected=[]}.disabled(lib.busy)
                }footer:{Text("Les fichiers déjà copiés restent en place. Chaque sous-dossier crée une playlist. Tu peux reprendre en scannant à nouveau le code.")}
                Section("Dossiers · tous par défaut"){
                    ForEach(folders,id:\.self){folder in
                        Button{if !selected.insert(folder).inserted{selected.remove(folder)}}label:{
                            Label(folder.isEmpty ? "À la racine":folder,systemImage:selected.contains(folder) ? "checkmark.circle.fill":"circle")
                        }
                    }
                }
            }
        }.navigationTitle("Depuis mon PC")
        .sheet(isPresented:$scanning){
            NavigationStack{QRReader{code in scanning=false;selected=[];lib.connect(code)}.navigationTitle("Scanner").navigationBarTitleDisplayMode(.inline).toolbar{Button("Fermer"){scanning=false}}}
        }
    }
}
