import SwiftUI
import WebKit
import AVFoundation

@main
struct AuralisApp: App {
    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
    }
    var body: some Scene {
        WindowGroup { MusicView().preferredColorScheme(.dark) }
    }
}

struct MusicView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.051, green: 0.051, blue: 0.063, alpha: 1)
        web.navigationDelegate = context.coordinator
        web.load(URLRequest(url: URL(string: "https://auralis-bibliotheque.espace-de-tr-0924.chatgpt.site/phone")!))
        return web
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            if url.scheme == "https" && url.host == "auralis-bibliotheque.espace-de-tr-0924.chatgpt.site" {
                decisionHandler(.allow)
            } else if url.scheme == "about" { decisionHandler(.allow) }
            else {
                if ["https", "http"].contains(url.scheme ?? "") { UIApplication.shared.open(url) }
                decisionHandler(.cancel)
            }
        }
    }
}
