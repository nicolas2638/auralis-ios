import SwiftUI

struct PublishedVersion: Decodable {
    let version: String
    let build: Int
    let ipa: String?
    let sha256: String?

    var download: URL? {
        guard let ipa, let url = URL(string: ipa), url.scheme == "https",
              url.host == "github.com", url.port == nil, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, !ipa.contains("%"), !ipa.contains(".."),
              url.path.range(of: #"^/nicolas2638/auralis-ios/raw/[0-9a-f]{40}/Distributions/Auralis-[0-9]+\.[0-9]+\.[0-9]+-unsigned\.ipa$"#,
                             options: .regularExpression) != nil,
              url.lastPathComponent == "Auralis-\(version)-unsigned.ipa",
              sha256?.range(of: #"^[a-f0-9]{64}$"#, options: .regularExpression) != nil else { return nil }
        return url
    }
}

@MainActor final class AppUpdates: ObservableObject {
    static let shared = AppUpdates()
    static let currentBuild = 520
    static let channel = URL(string: "https://raw.githubusercontent.com/nicolas2638/auralis-ios/auralis-ios-5-1/version.json")!
    @Published var automatic = (UserDefaults.standard.object(forKey: "autoCheck52") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(automatic, forKey: "autoCheck52") }
    }
    @Published private(set) var version: PublishedVersion?
    @Published private(set) var message = ""
    @Published private(set) var checking = false

    func check(manual: Bool = false) async {
        guard !checking, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let defaults = UserDefaults.standard
        let now = Date().timeIntervalSince1970
        if !manual {
            guard automatic else { return }
            if version == nil, let data = defaults.data(forKey: "iphone.channel52"),
               let old = try? JSONDecoder().decode(PublishedVersion.self, from: data), old.build > Self.currentBuild {
                version = old
            }
            let previous = defaults.double(forKey: "iphone.lastCheck52")
            if now >= previous && now - previous < 86400 { return }
        }
        checking = true
        defer { checking = false }
        do {
            var request = URLRequest(url: Self.channel, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
            request.httpShouldHandleCookies = false
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 2048 else { throw URLError(.badServerResponse) }
            let release = try JSONDecoder().decode(PublishedVersion.self, from: data)
            guard release.version.range(of: #"^\d{1,3}\.\d{1,3}\.\d{1,3}$"#, options: .regularExpression) != nil else {
                throw URLError(.cannotParseResponse)
            }
            defaults.set(data, forKey: "iphone.channel52")
            defaults.set(now, forKey: "iphone.lastCheck52")
            version = release.build > Self.currentBuild ? release : nil
            message = version == nil ? "Auralis est à jour." : "Nouvelle version disponible. Signature requise dans Sideloadly."
        } catch {
            if manual { message = "Vérification impossible. Réessaie avec Internet." }
        }
    }
}

struct UpdateButton: View {
    @ObservedObject var updater = AppUpdates.shared
    var body: some View {
        Toggle("Vérifier automatiquement", isOn: $updater.automatic)
        Text("À l’ouverture, au plus une fois par jour. Auralis consulte la version sur GitHub sans envoyer ta bibliothèque.")
            .font(.caption).foregroundStyle(.secondary)
        Button(updater.checking ? "Vérification…" : "Vérifier les mises à jour · 5.2.0") {
            Task { await updater.check(manual: true) }
        }.disabled(updater.checking)
        if !updater.message.isEmpty { Text(updater.message).font(.footnote) }
        UpdateLink()
    }
}
struct UpdateLink: View {
    @ObservedObject var updater = AppUpdates.shared
    var body: some View {
        if let release = updater.version {
            let url = release.download ?? URL(string: "https://github.com/nicolas2638/auralis-ios/actions?query=branch%3Aauralis-ios-5-1")!
            Link(destination: url) {
                Label("Auralis " + release.version + " disponible", systemImage: "arrow.down.circle.fill")
            }
        }
    }
}
