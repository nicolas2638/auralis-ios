import SwiftUI
import CoreHaptics
import MediaAccessibility
import AVFoundation

// The detector reads the decoded file, never the microphone. Keep only a few
// seconds of attack timestamps. No waveform or vibration track is written.
struct MusicPulse {
    let time: Double
    let level: Float
    let sharpness: Float
    var bass: Bool { sharpness < 0.30 }
}

struct PulseDetector {
    private var low: Float = 0
    private var previous: Float = 0
    private var previousBass: Float = 0
    private var average: Float = 0
    private var typicalRise: Float = 0
    private var last = -1.0
    private var pending: MusicPulse?

    mutating func inspect(_ buffer: AVAudioPCMBuffer, at start: Double) -> [MusicPulse] {
        let rate = buffer.format.sampleRate
        guard rate >= 4000, let data = buffer.floatChannelData, buffer.frameLength > 0 else { return [] }
        let count = Int(buffer.frameLength)
        let size = max(1, Int((rate * 0.012).rounded()))
        let stereo = buffer.format.channelCount > 1
        let k = Float(1 - exp(-2 * Double.pi * 155 / rate))
        var pulses: [MusicPulse] = []
        for first in stride(from: 0, to: count, by: size) {
            let end = min(first + size, count)
            var power: Float = 0, bassPower: Float = 0
            for i in first..<end {
                let x = stereo ? 0.5 * (data[0][i] + data[1][i]) : data[0][i]
                let sample = x.isFinite ? min(1, max(-1, x)) : 0
                low += k * (sample - low)
                power += sample * sample
                bassPower += low * low
            }
            let rms = sqrt(power / Float(end - first))
            let bass = sqrt(bassPower / Float(end - first))
            let rise = max(0, rms - previous) + 1.65 * max(0, bass - previousBass)
            let time = start + Double(first) / rate
            let threshold = max(0.012, typicalRise * 3.8, average * 0.20)
            // The first window may contain only a fraction of a bass wave.
            // Classify over 25 ms while keeping the original attack timestamp.
            if let point = pending, time - point.time >= 0.025 {
                pulses.append(point)
                pending = nil
            }
            if (rms > 0.012 && rise > threshold && time - last >= 0.135) || (pending != nil && rise > 0.012) {
                let weight = min(1, bass / max(0.001, rms))
                let strength = min(1, 0.19 + sqrt(rise) * 0.93 + weight * 0.17)
                if pending == nil { last = time }
                if strength > (pending?.level ?? 0) {
                    pending = MusicPulse(time: last, level: strength, sharpness: 0.74 - 0.66 * weight)
                }
            }
            typicalRise += 0.045 * (rise - typicalRise)
            average += 0.045 * (rms - average)
            previous = rms
            previousBass = bass
        }
        return pulses
    }

    static func scan(_ url: URL, from start: Double, through end: Double) throws -> [MusicPulse] {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let rate = file.processingFormat.sampleRate
        guard (4000...384000).contains(rate), (1...2).contains(file.processingFormat.channelCount),
              file.length > 0, end > start else { throw Message("Format audio incompatible.") }
        let frames = AVAudioFrameCount((rate * 0.012).rounded()) * 12
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else {
            throw Message("Décodage impossible.")
        }
        let boundary = min(file.length, Int64((end * rate).rounded()))
        file.framePosition = min(boundary, Int64(max(0, start - 0.55) * rate))
        var detector = PulseDetector()
        var events: [MusicPulse] = []
        while file.framePosition < boundary {
            try Task.checkCancellation()
            let origin = file.framePosition
            let n = AVAudioFrameCount(min(Int64(frames), boundary - origin))
            try file.read(into: buffer, frameCount: n)
            guard buffer.frameLength > 0, file.framePosition > origin else { break }
            let pulses = detector.inspect(buffer, at: Double(origin) / rate)
            events.append(contentsOf: pulses.filter { $0.time >= start && $0.time < end })
        }
        if let point = detector.pending, point.time >= start && point.time < end { events.append(point) }
        return events
    }
}

// Use the current audio clock rather than a repeating timer at the estimated BPM.
// This follows actual dynamics, rests, speed changes, track switches and seeking.
final class MusicTouch: ObservableObject {
    static let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    @Published var enabled = UserDefaults.standard.bool(forKey: "touch.enabled") {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "touch.enabled")
            if !enabled { halt() } else { status = "Prêt pour tes MP3" }
            refreshSystem()
        }
    }
    @Published var bassOnly = UserDefaults.standard.bool(forKey: "touch.bass") {
        didSet { UserDefaults.standard.set(bassOnly, forKey: "touch.bass") }
    }
    @Published var intensity = (UserDefaults.standard.object(forKey: "touch.level") as? Double) ?? 0.65 {
        didSet { UserDefaults.standard.set(intensity, forKey: "touch.level") }
    }
    @Published private(set) var status = "Prêt pour tes MP3"
    @Published var tryInBackground = UserDefaults.standard.bool(forKey: "touch.tryInBackground52") {
        didSet {
            UserDefaults.standard.set(tryInBackground, forKey: "touch.tryInBackground52")
            backgroundStopped = false
            halt()
        }
    }
    private var backgroundStopped = false
    private var canFollow: Bool { foreground || (tryInBackground && !backgroundStopped) }
    var foreground = true {
        didSet {
            if foreground { backgroundStopped = false }
            else if !tryInBackground { halt() }
        }
    }
    private var engine: CHHapticEngine?
    private var running = false
    private var effect: CHHapticPatternPlayer?
    private var retryAfter = 0.0
    private var source: URL?
    private var task: Task<Void, Never>?
    private var epoch = 0
    private var events: [MusicPulse] = []
    private var through = 0.0
    private var lastTime = -1.0
    private var lastTap = -1.0
    private var testID = 0

    // The local detector remains the default. In automatic mode an ISRC is
    // exposed to Now Playing only after iOS confirms a matching haptic track.
    @Published var preferSystem = UserDefaults.standard.bool(forKey: "touch.preferSystem") {
        didSet {
            UserDefaults.standard.set(preferSystem, forKey: "touch.preferSystem")
            refreshSystem()
        }
    }
    @Published private(set) var systemCode: String?
    var onSystemChange: (() -> Void)?
    private var selectedFile: URL?
    private var checkID = 0
    private var observer: NSObjectProtocol?

    init() {
        if #available(iOS 18.0, *) {
            observer = NotificationCenter.default.addObserver(
                forName: MAMusicHapticsManager.activeStatusDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.refreshSystem() }
        }
    }

    static func recordingCode(_ raw: String) -> String? {
        let code = raw.uppercased().filter { $0 != "-" && !$0.isWhitespace }
        guard code.count == 12, code.range(of: "^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$", options: .regularExpression) != nil
        else { return nil }
        return code
    }

    func selectFile(_ file: URL?) {
        selectedFile = file
        refreshSystem()
    }

    private func refreshSystem() {
        checkID += 1
        let key = checkID
        if systemCode != nil {
            systemCode = nil
            onSystemChange?()
        }
        guard #available(iOS 18.0, *), enabled, preferSystem, let file = selectedFile,
              MAMusicHapticsManager.shared.isActive else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let metadata = AVURLAsset(url: file).metadata
            let tag = metadata.first { item in
                let field = item.identifier?.rawValue.components(separatedBy: "/").last?.uppercased()
                return field == "TSRC" || field == "ISRC"
            }
            guard let raw = tag?.stringValue, let code = MusicTouch.recordingCode(raw) else { return }
            DispatchQueue.main.async {
                guard let self, self.checkID == key, self.selectedFile == file else { return }
                MAMusicHapticsManager.shared.checkHapticTrackAvailabilityForMedia(matchingCode: code) { [weak self] available in
                    DispatchQueue.main.async {
                        guard let self, self.checkID == key, available, self.selectedFile == file else { return }
                        self.halt()
                        self.systemCode = code
                        self.onSystemChange?()
                    }
                }
            }
        }
    }

    func halt() {
        epoch += 1
        task?.cancel()
        task = nil
        events.removeAll(keepingCapacity: true)
        through = 0
        lastTime = -1
        lastTap = -1
        source = nil
        testID += 1
        try? effect?.stop(atTime: CHHapticTimeImmediate)
        effect = nil
        engine?.stop(completionHandler: nil)
        engine = nil
        running = false
        retryAfter = 0
        status = "Prêt pour tes MP3"
    }

    private func prepare() throws -> CHHapticEngine {
        if let engine, running { return engine }
        let h = try CHHapticEngine(audioSession: tryInBackground ? AVAudioSession.sharedInstance() : nil)
        h.playsHapticsOnly = true
        h.stoppedHandler = { [weak self, weak h] _ in
            DispatchQueue.main.async {
                guard let self, let h, self.engine === h else { return }
                self.running = false
                if !self.foreground { self.backgroundStopped = true; self.halt() }
            }
        }
        h.resetHandler = { [weak self, weak h] in
            DispatchQueue.main.async {
                guard let self, let h, self.engine === h else { return }
                self.running = false
            }
        }
        try h.start()
        engine = h
        running = true
        return h
    }

    private func play(_ pulse: MusicPulse, volume: Float) {
        let now = ProcessInfo.processInfo.systemUptime
        guard Self.supported, canFollow, now >= retryAfter, volume > 0.06 else { return }
        do {
            let h = try prepare()
            let strength = min(1, max(0, pulse.level * Float(intensity) * volume))
            let parameters = [CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
                              CHHapticEventParameter(parameterID: .hapticSharpness, value: pulse.sharpness)]
            let event = CHHapticEvent(eventType: .hapticTransient, parameters: parameters, relativeTime: 0)
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try h.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            effect = player
            if source != nil && status != "Synchronisé avec la lecture" { status = "Synchronisé avec la lecture" }
        } catch {
            running = false
            if !foreground { backgroundStopped = true; halt() }
            retryAfter = now + 3
            status = "Vibrations indisponibles pour le moment"
        }
    }

    func test() {
        guard Self.supported, foreground else { return }
        testID += 1
        let current = testID
        play(MusicPulse(time: 0, level: 1, sharpness: 0.16), volume: 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.23) { [weak self] in
            guard let self, self.testID == current else { return }
            self.play(MusicPulse(time: 0, level: 0.82, sharpness: 0.68), volume: 1)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            if let self, self.testID == current, self.source == nil { self.halt() }
        }
    }

    private func load(_ file: URL, start: Double, end: Double) {
        let token = epoch
        task = Task.detached(priority: .userInitiated) { [weak self] in
            let pulses = try? PulseDetector.scan(file, from: start, through: end)
            guard !Task.isCancelled else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.epoch == token, self.source == file else { return }
                self.task = nil
                self.through = end
                if let pulses {
                    self.events.append(contentsOf: pulses)
                    if self.status == "Analyse du rythme…" { self.status = "À l’écoute des pulsations" }
                } else {
                    self.status = "Analyse impossible sur cet extrait"
                }
            }
        }
    }

    func follow(_ file: URL, at time: Double, duration: Double, volume: Float) {
        guard enabled, systemCode == nil, canFollow, Self.supported, duration > 0, time.isFinite else { return }
        if file != source || time < lastTime - 0.09 || (lastTime >= 0 && time - lastTime > 1) {
            if source != nil { halt() }
            source = file
            through = time
            status = "Analyse du rythme…"
        }
        lastTime = time
        if task == nil && through < duration && through - time < 2 {
            let start = max(through, time)
            if start < duration { load(file, start: start, end: min(duration, start + 8)) }
        }
        var best: MusicPulse?
        while let first = events.first, first.time <= time + 0.025 {
            events.removeFirst()
            guard first.time >= time - 0.08, first.time - lastTap > 0.125,
                  !bassOnly || first.bass else { continue }
            if first.level > (best?.level ?? 0) { best = first }
        }
        if let best { lastTap = best.time; play(best, volume: volume) }
    }
    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        task?.cancel()
        engine?.stop(completionHandler: nil)
    }
}

struct TouchControls: View {
    @ObservedObject var touch: MusicTouch
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $touch.enabled) {
                Label("Musique tactile", systemImage: "waveform.path")
                    .font(.headline)
            }.disabled(!MusicTouch.supported)
            if !MusicTouch.supported {
                Text("Les vibrations musicales ne sont pas disponibles sur cet appareil.").font(.footnote)
            } else if touch.enabled {
                if #available(iOS 18.0, *) {
                    Toggle("Privilégier la piste Apple", isOn: $touch.preferSystem).font(.subheadline)
                    if touch.preferSystem {
                        Text(touch.systemCode == nil
                             ? "Mode local. Si Musique tactile est active dans Accessibilité, iOS peut utiliser le code ISRC du morceau pour trouver une piste Apple."
                             : "Piste tactile Apple disponible. iOS gère les vibrations de ce morceau.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if touch.systemCode == nil { localControls }
            }
        }.padding(.vertical, 4)
    }
    private var localControls: some View {
        VStack(alignment: .leading, spacing: 12) {
                Picker("Vibrations", selection: $touch.bassOnly) {
                    Text("Rythme").tag(false)
                    Text("Basses").tag(true)
                }.pickerStyle(.segmented)
                HStack {
                    Text("Intensité").font(.subheadline)
                    Slider(value: $touch.intensity, in: 0.15...1, step: 0.05)
                        .accessibilityLabel("Intensité des vibrations")
                    Text("\(Int((touch.intensity * 100).rounded())) %").font(.caption.monospacedDigit())
                        .frame(minWidth: 42, alignment: .trailing)
                }
                HStack {
                    Text(touch.status).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Tester") { touch.test() }.buttonStyle(.bordered)
                        .accessibilityHint("Deux vibrations pour ajuster l’intensité")
                }
                Toggle("Essayer en arrière-plan", isOn: $touch.tryInBackground).font(.subheadline)
                Text(touch.tryInBackground
                    ? "Pendant la lecture, Auralis essaie de continuer les vibrations écran verrouillé ou dans une autre app. iOS peut les interrompre. La consommation peut augmenter."
                    : "Les vibrations locales suivent les morceaux quand Auralis est à l’écran.")
                    .font(.caption).foregroundStyle(.secondary)
        }
    }
}
