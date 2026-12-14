import Foundation

/// "Gym tomorrow 7am 1h green daily" → title, day, start, duration, colour, repeat.
enum QuickParse {
    struct Draft {
        var title = ""
        var day: String
        var start: Int? = nil
        var duration: Int? = nil
        var color: String? = nil
        var repeatRule: RepeatRule = .never
    }

    private static let weekdays = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]

    static func parse(_ text: String, base: String) -> Draft {
        var d = Draft(day: base)
        var t = " " + text + " "

        func take(_ pattern: String, _ handle: ([String]) -> Void) {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return }
            let ns = t as NSString
            guard let m = re.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) else { return }
            var groups: [String] = []
            for i in 0..<m.numberOfRanges {
                let r = m.range(at: i)
                groups.append(r.location == NSNotFound ? "" : ns.substring(with: r))
            }
            handle(groups)
            t = ns.replacingCharacters(in: m.range, with: " ")
        }

        // Duration: 45m, 1h, 1.5h, 90 min
        take(#"\s(\d+(?:\.\d+)?)\s?(h|hr|hrs|hour|hours|m|min|mins)\b"#) { g in
            let v = Double(g[1]) ?? 0
            d.duration = Int((g[2].lowercased().hasPrefix("h") ? v * 60 : v).rounded())
        }
        // Time: 7am, 7:30pm, at 6 pm
        take(#"\s(?:at\s)?(\d{1,2})(?::(\d{2}))?\s?(am|pm)\b"#) { g in
            var h = (Int(g[1]) ?? 0) % 12
            if g[3].lowercased() == "pm" { h += 12 }
            d.start = h * 60 + (Int(g[2]) ?? 0)
        }
        // Time: 9:00, 18:30
        if d.start == nil {
            take(#"\s(?:at\s)?(\d{1,2}):(\d{2})\b"#) { g in
                d.start = (Int(g[1]) ?? 0) * 60 + (Int(g[2]) ?? 0)
            }
        }
        // Day
        take(#"\s(today|tomorrow|mon|tue|wed|thu|fri|sat|sun)[a-z]*\b"#) { g in
            let w = g[1].lowercased()
            if w == "today" { d.day = base }
            else if w == "tomorrow" { d.day = Day.add(base, 1) }
            else if let target = weekdays.firstIndex(of: w) {
                var diff = target - Day.weekday(base)
                if diff < 0 { diff += 7 }
                d.day = Day.add(base, diff)
            }
        }
        // Repeat
        take(#"\s(every day|daily|weekdays|weekly)\b"#) { g in
            switch g[1].lowercased() {
            case "every day", "daily": d.repeatRule = .daily
            case "weekdays": d.repeatRule = .weekdays
            default: d.repeatRule = .weekly
            }
        }
        // Colour
        take(#"\s("# + Palette.keys.joined(separator: "|") + #")\b"#) { g in d.color = g[1].lowercased() }

        let title = t.split(whereSeparator: { $0 == " " }).joined(separator: " ")
        d.title = title.isEmpty ? "" : title.prefix(1).uppercased() + title.dropFirst()
        return d
    }

    static func summary(_ d: Draft) -> String {
        var parts = [Day.format(d.day, "EEE d MMM")]
        parts.append(d.start.map { Fmt.time($0) } ?? "anytime")
        if let m = d.duration { parts.append(Fmt.duration(m)) }
        if d.repeatRule != .never { parts.append(d.repeatRule.label.lowercased()) }
        return parts.joined(separator: " · ")
    }
}
