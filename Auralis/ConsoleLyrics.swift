import SwiftUI

enum WidgetDestination: String, Identifiable {
    case lyrics, standby
    var id: String { rawValue }
}

struct WidgetScreen: View {
    let destination: WidgetDestination
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        if destination == .lyrics {
            ConsoleLyrics()
        } else {
            NavigationStack {
                List {
                    if #available(iOS 17.0, *) { Section { StandByControls() } }
                    NavigationLink { ConsoleLyrics() } label: { Label("Paroles en grand", systemImage: "music.mic") }
                    NavigationLink { Lyrics() } label: { Label("Importer ou chercher les paroles", systemImage: "text.quote") }
                }
                .navigationTitle("En veille")
                .toolbar { Button("Fermer") { dismiss() } }
            }
        }
    }
}

struct ConsoleLyrics: View {
    @EnvironmentObject private var p: Player
    @EnvironmentObject private var lib: Library
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var simple
    @ObservedObject private var words = OfflineLyrics.shared
    @State private var lines = [Line]()
    @State private var keepAwake = false
    @State private var originalIdle: Bool?
    private var active: Int? { SyncedText.active(lines, at: p.elapsed) }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.036, green: 0.175, blue: 0.16), ink,
                                        Color(red: 0.09, green: 0.056, blue: 0.20)],
                               startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
                if let song = p.current {
                    VStack(spacing: 8) {
                        HStack(spacing: 12) {
                            Button { dismiss() } label: {
                                Image(systemName: "chevron.down").frame(width: 40, height: 40)
                            }.accessibilityLabel("Fermer")
                            Text("AURALIS").font(.caption.bold()).tracking(3).foregroundStyle(mint)
                            Spacer()
                            Button {
                                keepAwake.toggle()
                                adjustDisplay()
                            } label: {
                                Label(keepAwake ? "Écran maintenu" : "Garder allumé",
                                      systemImage: keepAwake ? "sun.max.fill" : "sun.max")
                                    .font(.caption.weight(.medium)).frame(minHeight: 40)
                            }
                        }
                        if wide {
                            HStack(spacing: 24) {
                                VStack(spacing: 9) {
                                    Art(t: song, size: min(155, max(64, geo.size.height * 0.32)))
                                        .shadow(color: .black.opacity(0.28), radius: 16, y: 7)
                                    title(song)
                                    transport
                                }.frame(width: min(266, geo.size.width * 0.33))
                                textPanel(size: min(35, max(23, geo.size.width * 0.041)))
                            }
                        } else {
                            HStack(spacing: 14) {
                                Art(t: song, size: 60)
                                title(song)
                            }
                            textPanel(size: 30)
                            transport
                        }
                        Slider(value: Binding(get: { min(p.elapsed, max(1, p.duration)) }, set: { p.seek($0) }),
                               in: 0...max(1, p.duration)).accessibilityLabel("Position")
                    }
                    .padding(.horizontal, wide ? 18 : 24)
                    .padding(.vertical, 4)
                } else {
                    VStack(spacing: 18) {
                        Image(systemName: "music.mic").font(.largeTitle).foregroundStyle(mint)
                        Text("Choisis un titre pour voir ses paroles.").font(.headline)
                        Button("Mes titres") { dismiss() }.buttonStyle(.bordered)
                    }
                }
            }
        }
        .navigationBarHidden(true).tint(mint)
        .onAppear { reload() }
        .onChange(of: p.current?.id) { _ in reload() }
        .onChange(of: words.revision) { _ in reload() }
        .onChange(of: phase) { _ in adjustDisplay() }
        .onChange(of: p.playing) { _ in adjustDisplay() }
        .onDisappear { restoreDisplay() }
    }

    private func title(_ song: Song) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(song.display).font(.headline).lineLimit(1)
            Text(song.artist.isEmpty ? "Auralis" : song.artist).foregroundStyle(.secondary).font(.subheadline).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var transport: some View {
        HStack(spacing: 15) {
            Button { p.previous() } label: { Image(systemName: "backward.end.fill").frame(width: 42, height: 44) }
                .accessibilityLabel("Précédent")
            Button { p.toggle() } label: {
                Image(systemName: p.playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 48))
            }.accessibilityLabel(p.playing ? "Pause" : "Lecture")
            Button { p.next() } label: { Image(systemName: "forward.end.fill").frame(width: 42, height: 44) }
                .accessibilityLabel("Suivant")
        }.font(.title2)
    }

    @ViewBuilder private func textPanel(size: CGFloat) -> some View {
        if lines.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "music.note").font(.largeTitle).foregroundStyle(mint)
                Text("Pas encore de paroles").font(.title2.bold())
                Text("Ouvre Paroles dans le lecteur pour importer un fichier LRC ou lancer une recherche.")
                    .foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            ScrollViewReader { reader in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 17) {
                        if lines.first?.time == nil {
                            Text("Texte sans minutage · Fais défiler à la main").font(.caption).foregroundStyle(mint)
                        }
                        ForEach(lines) { line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(.system(size: size, weight: .bold, design: .rounded))
                                .foregroundStyle(line.id == active ? mint : Color.white.opacity(line.time == nil ? 0.9 : 0.47))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle()).id(line.id)
                                .onTapGesture { if let time = line.time { p.seek(time) } }
                        }
                    }.padding(.vertical, 24)
                }
                .onAppear { if let i = active { reader.scrollTo(i, anchor: .center) } }
                .onChange(of: active) { i in
                    withAnimation(simple ? nil : .easeInOut(duration: 0.34)) { reader.scrollTo(i ?? 0, anchor: .center) }
                }
                .id(p.current?.id)
            }
        }
    }
    private func reload() {
        lines = SyncedText.parse(p.current.map { words.text(lib.song($0.id) ?? $0) } ?? "")
    }
    private func adjustDisplay() {
        if keepAwake && p.playing && phase == .active {
            if originalIdle == nil { originalIdle = UIApplication.shared.isIdleTimerDisabled }
            UIApplication.shared.isIdleTimerDisabled = true
        } else { restoreDisplay() }
    }
    private func restoreDisplay() {
        guard let old = originalIdle else { return }
        UIApplication.shared.isIdleTimerDisabled = old
        originalIdle = nil
    }
}
