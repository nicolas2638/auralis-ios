import SwiftUI
import WebKit
import AVFoundation
import UniformTypeIdentifiers

// This is an in-app browser for the official web player. No scripts, credentials,
// media URLs, library data or search queries pass between Auralis and the site.
@MainActor
final class LyraSession: NSObject, ObservableObject, WKNavigationDelegate {
    static let home = URL(string: "https://listen.lyramusic.app/")!
    @Published private(set) var tab = 0
    @Published private(set) var webView: WKWebView?
    @Published private(set) var playing = false
    @Published private(set) var ownsAudio = false
    @Published private(set) var loading = false
    @Published private(set) var problem: String?
    @Published private(set) var compact = false
    @Published private(set) var desktop = false
    @Published var note: String?
    @Published var imports = false
    private weak var native: Player?
    private var generation = 0
    private var polling = false
    private var pausingWeb = false

    func attach(_ player: Player) {
        native = player
        player.onNativeStart = { [weak self] in self?.nativeStarting() }
    }

    static func allowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return false }
        return url.host?.lowercased() == home.host
    }

    func select(_ destination: Int) {
        if destination == 4 {
            if webView == nil { prepareBrowser(); reload() }
            if tab == 4 && imports { imports = false }
        } else {
            webView?.endEditing(true)
        }
        tab = destination
    }

    func showWeb() {
        imports = false
        select(4)
    }

    func copyForSearch(_ t: Song) {
        let term = [t.artist,t.title].filter { !$0.isEmpty }.joined(separator:" ")
        guard !term.isEmpty else { return }
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier:term]],
            options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(180)])
        showWeb()
        note = "Titre copié. Colle-le dans la recherche de Lyra."
    }

    func prepareBrowser() {
        guard webView == nil else { return }
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.preferredContentMode = desktop ? .desktop : .mobile
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        let browser = WKWebView(frame:.zero,configuration:config)
        browser.navigationDelegate = self
        browser.allowsBackForwardNavigationGestures = true
        browser.isOpaque = false
        browser.backgroundColor = .black
        browser.scrollView.backgroundColor = .black
        browser.scrollView.keyboardDismissMode = .onDrag
        browser.scrollView.contentInsetAdjustmentBehavior = .never
        webView = browser
    }

    func switchLayout() {
        let next = !desktop
        close()
        desktop = next
        showWeb()
    }

    func reload() {
        problem = nil
        loading = true
        webView?.load(URLRequest(url:Self.home,timeoutInterval:35))
    }

    func changeZoom() {
        compact.toggle()
        webView?.pageZoom = compact ? 0.72 : 1
    }

    func back() {
        if let page = webView, page.canGoBack { page.goBack() }
        else { reload() }
    }

    func close() {
        generation += 1
        polling = false
        pausingWeb = false
        if let page = webView {
            page.navigationDelegate = nil
            page.endEditing(true)
            page.pauseAllMediaPlayback(completionHandler:nil)
            page.stopLoading()
        }
        webView = nil
        resetFocus()
        loading = false
        compact = false
        desktop = false
        note = nil
        problem = nil
        imports = false
        if tab == 4 { tab = 0 }
    }

    private func resetFocus() {
        if playing { playing = false }
        if ownsAudio { ownsAudio = false }
        native?.releaseWeb()
    }

    func refreshPlayback() {
        guard let page = webView, !polling, !pausingWeb else { return }
        let stamp = generation
        polling = true
        page.requestMediaPlaybackState { [weak self,weak page] state in
            guard let self,let page,self.webView === page,self.generation == stamp else { return }
            self.polling = false
            self.updateFocus(isPlaying:state == .playing)
        }
    }

    // Only take focus once WebKit reports playback. Browsing alone never stops a local song.
    func updateFocus(isPlaying:Bool) {
        guard !pausingWeb else { return }
        if isPlaying && !ownsAudio {
            native?.yieldToWeb()
            try? AVAudioSession.sharedInstance().setActive(true)
            ownsAudio = true
        }
        if playing != isPlaying { playing = isPlaying }
    }

    func pauseWeb() {
        guard let page=webView else {return}
        generation += 1
        let stamp=generation
        polling=false
        pausingWeb=true
        playing=false
        page.pauseAllMediaPlayback { [weak self] in
            guard let self,self.generation == stamp else {return}
            self.pausingWeb=false
        }
    }

    private func nativeStarting() {
        if webView != nil { pauseWeb() }
        resetFocus()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url=action.request.url else {decisionHandler(.cancel);return}
        // Permit HTTPS media frames, without letting custom schemes open other apps.
        if action.targetFrame?.isMainFrame == false {
            let frame = ["https","about","blob","data"].contains(url.scheme?.lowercased() ?? "")
            decisionHandler(frame ? .allow:.cancel)
            return
        }
        guard Self.allowed(url) else {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated || action.targetFrame?.isMainFrame == true {
                note="Ce lien quitte Lyra. Pour rester dans Auralis, choisis le mode invité."
            }
            return
        }
        if action.targetFrame == nil || action.navigationType == .linkActivated {
            decisionHandler(.cancel)
            if action.request.httpMethod == "GET" { webView.load(action.request) }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loading=true
        problem=nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading=false
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error:Error) {
        fail(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error:Error) {
        fail(error)
    }

    private func fail(_ error:Error) {
        if (error as NSError).code == NSURLErrorCancelled {return}
        loading=false
        problem="Le lecteur n’a pas pu se charger. Vérifie ta connexion ou ouvre tes imports."
        resetFocus()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loading=false
        problem="iOS a interrompu le lecteur. Tu peux le relancer."
        resetFocus()
    }
}

private struct LyraBrowser:UIViewRepresentable {
    let page:WKWebView
    func makeUIView(context:Context)->WKWebView {page}
    func updateUIView(_ uiView:WKWebView,context:Context){}
}

struct LyraPanel:View {
    @EnvironmentObject private var lyra:LyraSession
    @AppStorage("lyraGuestTipClosed") private var tipClosed=false
    @Environment(\.verticalSizeClass) private var vertical
    @State private var help=false
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:10){
                Button{lyra.back()}label:{
                    Image(systemName:"chevron.left").frame(width:36,height:42)
                }.accessibilityLabel("Retour dans Lyra").disabled(lyra.imports)
                Picker("Lyra",selection:$lyra.imports){
                    Text("Lyra en ligne").tag(false)
                    Text("Mes imports").tag(true)
                }.pickerStyle(.segmented)
                if lyra.playing{
                    Button{lyra.pauseWeb()}label:{
                        Image(systemName:"pause.fill").frame(width:34,height:42)
                    }.accessibilityLabel("Pause Lyra")
                }
                Menu{
                    Button{help=true}label:{Label("Comment écouter",systemImage:"questionmark.circle")}
                    Button{lyra.changeZoom()}label:{
                        Label(lyra.compact ? "Taille normale":"Réduire le zoom",systemImage:"textformat.size")
                    }
                    Button{lyra.switchLayout()}label:{
                        Label(lyra.desktop ? "Recharger en mode mobile":"Recharger en mode ordinateur",systemImage:"desktopcomputer")
                    }
                    Button{lyra.imports=false;lyra.reload()}label:{Label("Recharger Lyra",systemImage:"arrow.clockwise")}
                    Button(role:.destructive){lyra.close()}label:{Label("Fermer le lecteur Lyra",systemImage:"xmark.circle")}
                }label:{Image(systemName:"ellipsis.circle").font(.title3).frame(width:36,height:42)}
                .accessibilityLabel("Options de Lyra")
            }.padding(.horizontal,8)
            if !lyra.imports {
                if let note=lyra.note {
                    tip(note){lyra.note=nil}
                } else if !tipClosed && vertical != .compact {
                    tip("Choisis « Listen without an account », puis cherche un titre dans Lyra et touche le résultat."){tipClosed=true}
                }
            }
            ZStack{
                if let page=lyra.webView {
                    LyraBrowser(page:page)
                        .allowsHitTesting(!lyra.imports)
                        .accessibilityHidden(lyra.imports)
                }
                if let problem=lyra.problem{
                    VStack(spacing:14){
                        Image(systemName:"wifi.exclamationmark").font(.largeTitle).foregroundStyle(mint)
                        Text(problem).multilineTextAlignment(.center)
                        Button("Réessayer"){lyra.reload()}.buttonStyle(.bordered)
                        Button("Mes imports"){lyra.imports=true}
                    }.padding().frame(maxWidth:.infinity,maxHeight:.infinity).background(ink)
                }
                if lyra.loading {
                    ProgressView().tint(mint).padding(10).background(.ultraThinMaterial,in:Capsule()).allowsHitTesting(false)
                }
                if lyra.imports { LyraImports().background(ink) }
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity)
        }.background(ink)
        .onChange(of:lyra.imports){value in if value{lyra.webView?.endEditing(true)}}
        .alert("Écouter dans Auralis",isPresented:$help){
            Button("Compris"){}
        } message:{
            Text("Sur listen.lyramusic.app, choisis le mode invité, puis utilise la loupe de Lyra. Si la page paraît trop large, tourne l’iPhone ou réduis le zoom. Tu peux changer d’onglet pendant l’écoute. La lecture écran verrouillé dépend du site et d’iOS. Tes MP3 restent disponibles hors ligne dans Mes imports.")
        }
    }

    private func tip(_ text:String,close:@escaping ()->Void)->some View {
        HStack(spacing:10){
            Text(text).font(.footnote).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:0)
            Button(action:close){Image(systemName:"xmark").frame(width:32,height:36)}.accessibilityLabel("Masquer ce conseil")
        }.padding(.horizontal,14).padding(.vertical,6).background(mint.opacity(0.10))
    }
}

struct LyraBar:View {
    @EnvironmentObject private var lyra:LyraSession
    var body:some View {
        HStack(spacing:10){
            Button{lyra.showWeb()}label:{
                HStack(spacing:12){
                    Image(systemName:lyra.playing ? "waveform":"waveform.circle").font(.title2)
                    VStack(alignment:.leading,spacing:2){
                        Text("Lyra").font(.headline).foregroundStyle(.white)
                        Text(lyra.playing ? "Lecture en cours":"Retour au lecteur").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }.contentShape(Rectangle())
            }
            Button{
                if lyra.playing {lyra.pauseWeb()}else{lyra.showWeb()}
            }label:{Image(systemName:lyra.playing ? "pause.fill":"arrow.up.right.square").font(.title3).frame(width:44,height:44)}
                .accessibilityLabel(lyra.playing ? "Pause Lyra":"Afficher Lyra")
            Button{lyra.close()}label:{Image(systemName:"xmark").frame(width:38,height:44)}.accessibilityLabel("Fermer Lyra")
        }.padding(.horizontal,16).padding(.vertical,6).background(.thinMaterial)
    }
}

extension Library {
    func lyraSongs(matching text:String)->[Song] {
        let term=text.trimmingCharacters(in:.whitespacesAndNewlines)
        var seen=Set<String>()
        let ids=db.playlists.filter{$0.kind=="Lyra"}.flatMap{$0.trackIds}
        return ids.compactMap{ id in
            guard seen.insert(id).inserted,let t=song(id),t.matches(term) else{return nil}
            return t
        }
    }
}

private struct LyraImports:View {
    @EnvironmentObject var lib:Library
    @EnvironmentObject var lyra:LyraSession
    @State private var query=""
    @State private var importing=false
    var body:some View{
        let matches=lib.lyraSongs(matching:query)
        let offline=matches.filter{$0.file != nil}
        let missing=matches.filter{$0.file == nil}
        NavigationStack{
            List{
                Button{importing=true}label:{Label("Importer des listes Lyra",systemImage:"square.and.arrow.down")}.disabled(lib.busy)
                if matches.isEmpty{
                    Text(query.isEmpty ? "Choisis ton export JSON. Auralis retrouve les MP3 correspondants dans ta bibliothèque.":"Aucun titre correspondant dans tes imports.")
                        .foregroundStyle(.secondary)
                }
                if !offline.isEmpty{
                    Section("Sur cet iPhone · \(offline.count)"){
                        StartButtons(items:offline)
                        SongRows(items:offline)
                    }
                }
                if !missing.isEmpty{
                    Section{
                        ForEach(missing){t in
                            Button{lyra.copyForSearch(t)}label:{
                                HStack{
                                    VStack(alignment:.leading){
                                        Text(t.display).lineLimit(1).foregroundStyle(.white)
                                        Text(t.artist).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName:"doc.on.doc")
                                }
                            }.accessibilityHint("Copier le titre et afficher Lyra")
                        }
                    }header:{Text("À retrouver · \(missing.count)")}footer:{
                        Text("Touche un titre pour copier le nom et l’artiste, puis colle-les dans la recherche de Lyra.")
                    }
                }
            }.navigationTitle("Mes imports Lyra").navigationBarTitleDisplayMode(.inline)
                .searchable(text:$query,prompt:"Titre, artiste ou album")
                .fileImporter(isPresented:$importing,allowedContentTypes:[.data],allowsMultipleSelection:true){result in
                    switch result{
                    case .success(let urls):lib.loadFiles(urls)
                    case .failure(let error):lib.notice=error.localizedDescription
                    }
                }
        }
    }
}
