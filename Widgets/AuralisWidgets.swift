import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

private let sea = Color(red: 0.39, green: 0.97, blue: 0.78)
private let night = Color(red: 0.035, green: 0.074, blue: 0.106)
private let theme = LinearGradient(colors: [Color(red: 0.05, green: 0.21, blue: 0.22), night,
                                            Color(red: 0.10, green: 0.075, blue: 0.23)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
private let lyricsURL = URL(string: "auralis-widget://lyrics")!
private let standURL = URL(string: "auralis-widget://standby")!
private let homeURL = URL(string: "auralis-widget://home")!

@main
struct AuralisWidgetBundle: WidgetBundle {
    var body: some Widget {
        ListeningActivity()
        ControllerWidget()
        LyricsWidget()
    }
}

private struct PulseMark: View {
    var body: some View {
        HStack(spacing: 2.4) {
            ForEach(0..<5, id: \.self) { i in
                Capsule().frame(width: 3, height: CGFloat([7, 16, 24, 13, 8][i]))
            }
        }.foregroundStyle(sea).widgetAccentable().accessibilityHidden(true)
    }
}

private struct LiveTransport: View {
    let playing: Bool
    var body: some View {
        HStack(spacing: 6) {
            Button(intent: AuralisToggleIntent()) {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold)).frame(width: 36, height: 36)
                    .foregroundStyle(night).background(sea, in: Circle())
            }.accessibilityLabel(playing ? "Pause" : "Lecture")
            Button(intent: AuralisNextIntent()) {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 15, weight: .semibold)).frame(width: 34, height: 36)
                    .foregroundStyle(.white).background(.white.opacity(0.13), in: Circle())
            }.accessibilityLabel("Suivant")
        }.buttonStyle(.plain)
    }
}

private struct LiveCard: View {
    let state: ListeningAttributes.ContentState
    let stale: Bool
    @Environment(\.isActivityFullscreen) private var fullscreen
    @Environment(\.isLuminanceReduced) private var dimmed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                PulseMark().frame(width: 35, height: 36)
                    .background(sea.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.title).font(.system(size: fullscreen ? 17 : 16, weight: .bold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Text(state.artist.isEmpty ? "Auralis" : state.artist)
                        .font(.system(size: 12, weight: .medium)).lineLimit(1).foregroundStyle(.white.opacity(0.74))
                }.frame(maxWidth: .infinity, alignment: .leading)
                LiveTransport(playing: state.playing && !stale)
            }
            if stale {
                Text("Ouvre Auralis pour actualiser").font(.subheadline)
            } else if state.hasTiming {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.line.isEmpty ? "♪" : state.line)
                        .font(.system(size: fullscreen ? 23 : 21, weight: .bold, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.68).foregroundStyle(sea)
                    if !state.following.isEmpty {
                        Text(state.following).font(.system(size: 14, weight: .medium))
                            .lineLimit(1).foregroundStyle(.white.opacity(0.62))
                    }
                }
                .id(state.line + state.following)
                .transition(dimmed || reduceMotion ? .identity : .push(from: .bottom))
                .frame(maxWidth: .infinity, alignment: .leading).clipped()
                .animation(dimmed || reduceMotion ? nil : .easeInOut(duration: 0.24), value: state.line)
            } else {
                Text(state.line).font(.system(size: 15, weight: .medium)).lineLimit(2)
                    .foregroundStyle(.white.opacity(0.85))
            }
            if !stale && state.duration > 0 {
                if state.playing {
                    ProgressView(timerInterval: state.start...state.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(sea).frame(height: 5)
                } else {
                    ProgressView(value: Double(state.elapsed), total: Double(max(1, state.duration)))
                        .tint(sea).frame(height: 5)
                }
            }
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 15).padding(.vertical, 11)
        .frame(maxHeight: 158)
        .activityBackgroundTint(night)
        .activitySystemActionForegroundColor(sea)
        .widgetURL(lyricsURL)
    }
}

private struct ListeningActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ListeningAttributes.self) { context in
            LiveCard(state: context.state, stale: context.isStale)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack { PulseMark(); Text("Auralis").font(.caption.bold()) }.padding(.leading, 5)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveTransport(playing: context.state.playing && !context.isStale)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text([context.state.title, context.state.artist].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline.weight(.semibold)).lineLimit(1)
                        if !context.isStale && !context.state.line.isEmpty {
                            Text(context.state.line).foregroundStyle(sea).font(.headline).lineLimit(2)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10)
                }
            } compactLeading: {
                Image(systemName: context.state.playing ? "waveform" : "pause.fill").foregroundStyle(sea)
            } compactTrailing: {
                if context.state.playing && !context.isStale && context.state.duration > 0 {
                    ProgressView(timerInterval: context.state.start...context.state.end, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.circular).tint(sea).frame(width: 19, height: 19)
                } else { Image(systemName: "music.note").foregroundStyle(sea) }
            } minimal: {
                Image(systemName: "music.mic").foregroundStyle(sea)
                    .accessibilityLabel("Auralis · " + context.state.title)
            }
            .keylineTint(sea).widgetURL(lyricsURL)
        }
    }
}

private struct ShortcutEntry: TimelineEntry { let date: Date }
private struct Shortcuts: TimelineProvider {
    func placeholder(in context: Context) -> ShortcutEntry { ShortcutEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (ShortcutEntry) -> Void) {
        completion(placeholder(in: context))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ShortcutEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

private struct ControllerView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.showsWidgetContainerBackground) var background
    var body: some View {
        let compact = family == .accessoryRectangular
        return VStack(alignment: .leading, spacing: compact ? 3 : 10) {
            if !compact {
                HStack { PulseMark(); Spacer(); Text("Auralis").font(.headline.bold()) }
                Spacer(minLength: 0)
            }
            HStack(spacing: 0) {
                Button(intent: AuralisPreviousIntent()) {
                    Image(systemName: "backward.end.fill").frame(maxWidth: .infinity, minHeight: 36)
                }.accessibilityLabel("Précédent")
                Button(intent: AuralisToggleIntent()) {
                    Image(systemName: "playpause.fill").frame(width: compact ? 35 : 44, height: compact ? 35 : 44)
                        .background(sea.opacity(0.23), in: Circle())
                }.accessibilityLabel("Reprendre ou mettre en pause")
                Button(intent: AuralisNextIntent()) {
                    Image(systemName: "forward.end.fill").frame(maxWidth: .infinity, minHeight: 36)
                }.accessibilityLabel("Suivant")
            }.buttonStyle(.plain).font(.headline)
            if !compact {
                Spacer(minLength: 0)
                Text("Mon lecteur").font(.caption.weight(.medium)).opacity(0.75)
            }
        }
        .foregroundStyle(background && !compact ? Color.white : Color.primary)
        .containerBackground(for: .widget) { theme }
        .widgetURL(homeURL)
    }
}

private struct ControllerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AuralisTransport", provider: Shortcuts()) { _ in ControllerView() }
            .configurationDisplayName("Auralis · Commandes")
            .description("Reprends la lecture, fais une pause ou change de morceau.")
            .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

private struct LyricsShortcutView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.showsWidgetContainerBackground) var background
    var body: some View {
        Group {
            if family == .accessoryCircular {
                Image(systemName: "music.mic").font(.title2).accessibilityLabel("Auralis, paroles")
            } else {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: "quote.opening").font(.largeTitle.bold()).foregroundStyle(sea).widgetAccentable()
                        Spacer(minLength: 2)
                        Text("Paroles").font(.title3.bold()).minimumScaleFactor(0.75).lineLimit(1)
                        Label("En veille", systemImage: "moon.stars.fill").font(.caption.weight(.medium)).opacity(0.79)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if family == .systemMedium {
                        VStack(alignment: .leading, spacing: 5) {
                            shortcut("Plein écran", icon: "rectangle.expand.vertical", url: lyricsURL)
                            shortcut("Playlists", icon: "music.note.list", url: URL(string: "auralis-widget://lists")!)
                            shortcut("Pour toi", icon: "sparkles", url: URL(string: "auralis-widget://mix")!)
                        }
                    }
                }.foregroundStyle(background ? Color.white : Color.primary)
            }
        }.containerBackground(for: .widget) { theme }
        .widgetURL(family == .accessoryCircular ? lyricsURL : standURL)
    }
    func shortcut(_ label: String, icon: String, url: URL) -> some View {
        Link(destination: url) {
            Label(label, systemImage: icon).font(.caption.bold()).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6).padding(.horizontal, 10)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
        }
    }
}

private struct LyricsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AuralisLyrics", provider: Shortcuts()) { _ in LyricsShortcutView() }
            .configurationDisplayName("Auralis · Paroles et veille")
            .description("Ouvre l’affichage des paroles ou active l’activité en direct pour En veille.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}
