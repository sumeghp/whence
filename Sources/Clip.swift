// What Whence keeps, and how it's written out. Nothing here touches the system, so all of it can be tested.

import Foundation

/// Where a piece of text came from. Only what could be found is filled in.
struct Source: Codable, Equatable {
    var app: String
    var bundleID: String = ""
    var title: String?
    var url: String?
    var file: String?
    var page: Int?

    var host: String? {
        guard let url, let h = URLComponents(string: url)?.host else { return nil }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
    var fileName: String? { file.map { ($0 as NSString).lastPathComponent } }

    /// The best short name for it.
    var name: String {
        if let fileName { return fileName }
        if let title, !title.isEmpty { return title }
        return host ?? app
    }
}

struct Clip: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var date: Date
    var starred = false
    var source: Source
}

enum PasteStyle { case text, withSource, reference }

enum Write {
    static func out(_ clip: Clip, as style: PasteStyle) -> String {
        switch style {
        case .text: return clip.text
        case .withSource: return "“" + clip.text.trimmingCharacters(in: .whitespacesAndNewlines) + "”\n— " + place(clip.source)
        case .reference: return reference(clip)
        }
    }

    /// One line of it, cut at a word where possible.
    static func short(_ text: String, _ limit: Int) -> String {
        let line = text.prefix(limit * 4).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard line.count > limit else { return line }
        let cut = line.prefix(limit)
        // Some languages have no spaces, and some words are very long, so only go back a little way.
        if let space = cut.lastIndex(of: " "), cut.distance(from: space, to: cut.endIndex) < 15 { return cut[..<space] + "…" }
        return cut + "…"
    }

    /// "Title, https://…" or "report.pdf, p. 3".
    static func place(_ s: Source) -> String {
        var parts = [s.name]
        if let page = s.page { parts.append("p. \(page)") }
        if let url = s.url, url != s.name { parts.append(url) }
        return parts.joined(separator: ", ")
    }

    /// A starting point for a reference. There's no author or year, because the clipboard doesn't know them.
    static func reference(_ clip: Clip) -> String {
        let s = clip.source
        let when = day(clip.date)
        guard let url = s.url else {
            var line = s.name
            if let page = s.page { line += ", p. \(page)" }
            return line + " (copied \(when))."
        }
        var parts = [s.name]
        if let host = s.host, host != s.name { parts.append(host) }
        return parts.joined(separator: ". ") + ". \(url) (accessed \(when))."
    }

    static func day(_ date: Date, zone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = zone
        f.dateFormat = "d MMMM yyyy"
        return f.string(from: date)
    }

    static func markdown(_ clips: [Clip]) -> String {
        var out = "# Clips from Whence\n"
        for c in clips {
            let quoted = c.text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").map { "> " + $0 }
            out += "\n" + quoted.joined(separator: "\n") + "\n\n"
            var place = c.source.name
            if let url = c.source.url { place = "[" + place.replacingOccurrences(of: "]", with: "\\]") + "](" + url + ")" }
            if let page = c.source.page { place += ", p. \(page)" }
            out += "— " + place + ", " + day(c.date) + "\n"
        }
        return out
    }
}

/// Tidying what apps report about themselves.
enum Tidy {
    static let browsers: [String: [String]] = [
        "com.apple.Safari": [], "com.google.Chrome": ["Google Chrome"], "com.microsoft.edgemac": ["Microsoft Edge", "Microsoft\u{200B} Edge"],
        "com.brave.Browser": ["Brave"], "org.mozilla.firefox": ["Mozilla Firefox", "Firefox"], "company.thebrowser.Browser": ["Arc"],
        "com.vivaldi.Vivaldi": ["Vivaldi"], "com.operasoftware.Opera": ["Opera"], "ai.perplexity.comet": ["Comet"], "org.chromium.Chromium": ["Chromium"],
    ]
    static func isBrowser(_ id: String) -> Bool { browsers[id] != nil }

    /// "Page - Google Chrome - Sumegh" becomes "Page".
    static func title(_ raw: String?, bundleID: String) -> String? {
        guard var t = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        for name in browsers[bundleID] ?? [] {
            for dash in [" - ", " — ", " – "] {
                if let cut = t.range(of: dash + name, options: .backwards) { t = String(t[..<cut.lowerBound]) }
            }
        }
        return t.isEmpty ? nil : t
    }

    static func isPrivate(_ title: String?) -> Bool {
        guard let title else { return false }
        return ["(Incognito)", "InPrivate", "Private Browsing", "(Private)"].contains { title.contains($0) }
    }

    /// Drops tracking codes and any user name or password. nil for anything that isn't a web page.
    static func url(_ raw: String?) -> String? {
        guard let raw, var c = URLComponents(string: raw), let scheme = c.scheme?.lowercased(),
              ["http", "https"].contains(scheme), c.host?.isEmpty == false else { return nil }
        c.user = nil; c.password = nil
        if let items = c.queryItems {
            let tracking: Set<String> = ["fbclid", "gclid", "igshid", "mc_cid", "mc_eid", "msclkid", "yclid"]
            let kept = items.filter { !tracking.contains($0.name.lowercased()) && !$0.name.lowercased().hasPrefix("utm_") }
            if kept.count != items.count { c.queryItems = kept.isEmpty ? nil : kept }
        }
        return c.string
    }

    static func file(_ raw: String?) -> String? {
        guard let raw, let u = URL(string: raw), u.isFileURL, !u.path.isEmpty, u.path != "/" else { return nil }
        return u.path
    }

    /// Preview and others put "Page 3 of 10" in the window's title.
    static func page(_ title: String?) -> Int? {
        guard let title, let r = title.range(of: #"\bpage\s+\d+\s+of\s+\d+"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return title[r].split(whereSeparator: { !$0.isNumber }).first.flatMap { Int($0) }
    }
}

/// The list itself: newest first, no doubles, old ones let go.
enum Shelf {
    static let most = 1000
    static let longest = 20_000

    static func adding(_ clip: Clip, to clips: [Clip]) -> [Clip] {
        var new = clip
        var rest = clips
        // The same words from the same place move back to the top. From somewhere else they're a new clip.
        if let i = rest.firstIndex(where: { $0.text == clip.text && $0.source.url == clip.source.url && $0.source.file == clip.source.file }) {
            new.id = rest[i].id
            new.starred = rest[i].starred
            rest.remove(at: i)
        }
        return [new] + rest
    }

    /// Starred clips are never let go.
    static func pruned(_ clips: [Clip], days: Int, now: Date = Date()) -> [Clip] {
        let oldest = now.addingTimeInterval(-Double(days) * 86_400)
        var plain = 0
        return clips.filter { c in
            if c.starred { return true }
            plain += 1
            return plain <= most && c.date >= oldest
        }
    }

    /// Every word has to appear somewhere: in the text, the title, the address or the app's name.
    static func search(_ clips: [Clip], _ query: String) -> [Clip] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return clips }
        return clips.filter { c in
            let s = c.source
            let all = [c.text, s.title ?? "", s.url ?? "", s.fileName ?? "", s.app].joined(separator: "\n").lowercased()
            return words.allSatisfy { all.contains($0) }
        }
    }
}
