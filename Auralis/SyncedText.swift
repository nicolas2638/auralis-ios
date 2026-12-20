import Foundation

struct Line: Identifiable, Equatable {
    let id: Int
    let time: Double?
    let text: String
}

enum SyncedText {
    private static let timestamp = try! NSRegularExpression(pattern: #"\[(\d{1,3}):([0-5]?\d(?:[.,]\d{1,3})?)\]"#)
    private static let offsetTag = try! NSRegularExpression(pattern: #"\[offset:\s*([+-]?\d{1,8})\]"#, options: .caseInsensitive)
    private static let wordTag = try! NSRegularExpression(pattern: #"<\d{1,3}:[0-5]?\d(?:[.,]\d{1,3})?>"#)

    static func parse(_ raw: String) -> [Line] {
        let source = raw.replacingOccurrences(of: "\u{FEFF}", with: "")
        let body = source as NSString
        let off = offsetTag.firstMatch(in: source, range: NSRange(location: 0, length: body.length))
        let shift = (off.flatMap { Double(body.substring(with: $0.range(at: 1))) } ?? 0) / 1000
        var moments = [(Double, Int, String)]()
        var plain = [String]()
        for row in source.components(separatedBy: .newlines) {
            if moments.count >= 3000 || plain.count >= 6000 { break }
            let trimmed = row.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let str = trimmed as NSString
            let range = NSRange(location: 0, length: str.length)
            let stamps = timestamp.matches(in: trimmed, range: range)
            if stamps.isEmpty {
                if trimmed.range(of: #"^\[\w{1,10}:.*\]$"#, options: .regularExpression) == nil {
                    plain.append(trimmed)
                }
                continue
            }
            let lyric = timestamp.stringByReplacingMatches(in: trimmed, range: range, withTemplate: "")
            let text = wordTag.stringByReplacingMatches(in: lyric, range: NSRange(location: 0, length: (lyric as NSString).length),
                                                       withTemplate: "").trimmingCharacters(in: .whitespaces)
            for stamp in stamps.prefix(3000 - moments.count) {
                guard let m = Double(str.substring(with: stamp.range(at: 1))),
                      let s = Double(str.substring(with: stamp.range(at: 2)).replacingOccurrences(of: ",", with: ".")) else { continue }
                moments.append((max(0, m * 60 + s - shift), moments.count, text))
            }
        }
        guard moments.contains(where: { !$0.2.isEmpty }) else {
            return plain.enumerated().map { Line(id: $0.offset, time: nil, text: $0.element) }
        }
        moments.sort { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 }
        var result = [Line]()
        for (t, _, text) in moments {
            if let last = result.last, last.time == t {
                guard !text.isEmpty, text != last.text else { continue }
                result[result.count - 1] = Line(id: last.id, time: t, text: last.text.isEmpty ? text : last.text + " · " + text)
            } else {
                result.append(Line(id: result.count, time: t, text: text))
            }
        }
        return result
    }

    static func active(_ lines: [Line], at elapsed: Double) -> Int? {
        guard elapsed.isFinite, lines.first?.time != nil else { return nil }
        var lower = 0, upper = lines.count
        while lower < upper {
            let m = (lower + upper) / 2
            if (lines[m].time ?? .infinity) <= elapsed { lower = m + 1 } else { upper = m }
        }
        return lower > 0 ? lower - 1 : nil
    }
}
