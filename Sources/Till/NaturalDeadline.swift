import Foundation

public struct ParsedDeadline: Sendable, Equatable {
    public enum Kind: String, Sendable { case quick, dated }

    public let deadline: Date
    public let approachWindow: TimeInterval
    public let kind: Kind
    /// True only for plain-date input: `deadline` is then the date at the suggested
    /// 09:00 local time and the creation flow must prompt for a time (design §5, §7.1).
    public let timePromptRequired: Bool

    public init(deadline: Date, approachWindow: TimeInterval, kind: Kind, timePromptRequired: Bool) {
        self.deadline = deadline
        self.approachWindow = approachWindow
        self.kind = kind
        self.timePromptRequired = timePromptRequired
    }
}

public enum NaturalDeadlineError: Error, Equatable, Sendable {
    case empty
    case unrecognized
    case repeatedUnit
    case nonPositiveAmount
    case amountTooLarge
    case missingTime
    case invalidTime
    case invalidDate
    case alreadyPassed

    /// Inline hint text shown in the add field. No dialogs.
    public var hint: String {
        switch self {
        case .empty: return "Try “in 20 min”, “Fri 5pm” or “Nov 15”."
        case .unrecognized: return "Try “in 20 min”, “5pm”, “Fri 5pm” or “Nov 15”."
        case .repeatedUnit: return "Use each unit once, e.g. “1 day 2 hours”."
        case .nonPositiveAmount: return "Use an amount of 1 or more."
        case .amountTooLarge: return "That amount is too large."
        case .missingTime: return "Add a time, e.g. “Fri 5pm” or “tomorrow 9am”."
        case .invalidTime: return "Use a time like 5pm, 5:30pm, 17:00 or noon."
        case .invalidDate: return "That date doesn’t exist, e.g. “Nov 15”."
        case .alreadyPassed: return "That time has already passed."
        }
    }
}

/// Pure natural-language deadline parser (design §7.1, widened 2026-11-27). Stateless, no
/// clock inside.
///
/// Forms (case-insensitive, commas ignored, `@` means `at`):
/// - durations: `[in] 20 min`, `1 day 2 hours`, `2 weeks`, `90 seconds`, `a week`, `an hour`,
///   `half an hour`; each unit at most once, any order;
/// - a day and a time: `today|tomorrow|fri [at] 5pm|17:00|noon|midnight`;
/// - a bare time: `5pm`, `at 17:00`, `noon`: the next time the clock shows it;
/// - a date, optionally with a year and a time: `Nov 15`, `15 Nov`, `Nov 15th 5pm`,
///   `15 November 2027 at noon`. A date without a time asks for one (`timePromptRequired`).
public enum NaturalDeadline {
    public static let quickApproachWindow: TimeInterval = 30 * 60
    public static let datedApproachWindow: TimeInterval = 2 * 60 * 60
    public static let suggestedHour = 9
    static let maxAmount = 100_000

    public static func parse(
        _ input: String, now: Date, calendar: Calendar, timeZone: TimeZone
    ) throws -> ParsedDeadline {
        var cal = calendar
        cal.timeZone = timeZone

        let tokens = tokenize(input)
        guard let first = tokens.first else { throw NaturalDeadlineError.empty }
        let rest = Array(tokens.dropFirst())

        if first == "in" {
            return try parseQuick(rest, now: now, calendar: cal)
        }
        if first == "today" || first == "tomorrow" {
            let (hour, minute) = try parseClock(withoutLeadingAt(rest))
            let offset = first == "today" ? 0 : 1
            guard let moment = resolveMoment(dayOffset: offset, hour: hour, minute: minute, now: now, calendar: cal) else {
                throw NaturalDeadlineError.unrecognized
            }
            guard moment > now else { throw NaturalDeadlineError.alreadyPassed }
            return dated(moment)
        }
        if let weekday = weekdayNumber(first) {
            let (hour, minute) = try parseClock(withoutLeadingAt(rest))
            let today = cal.startOfDay(for: now)
            let current = cal.component(.weekday, from: today)
            let delta = (weekday - current + 7) % 7
            guard var moment = resolveMoment(dayOffset: delta, hour: hour, minute: minute, now: now, calendar: cal) else {
                throw NaturalDeadlineError.unrecognized
            }
            if moment <= now {
                guard let next = resolveMoment(dayOffset: delta + 7, hour: hour, minute: minute, now: now, calendar: cal) else {
                    throw NaturalDeadlineError.unrecognized
                }
                moment = next
            }
            return dated(moment)
        }
        if let month = monthNumber(first) {
            guard let day = rest.first.flatMap(dayNumber) else { throw NaturalDeadlineError.unrecognized }
            return try parseDate(day: day, month: month, rest: Array(rest.dropFirst()), now: now, calendar: cal)
        }
        if first == "at" || first == "noon" || first == "midnight" {
            return try parseBareClock(tokens, now: now, calendar: cal)
        }
        if first == "a" || first == "an" || first == "half" {
            return try parseQuick(tokens, now: now, calendar: cal)
        }
        if first.first.map(isDigit) == true {
            return try parseDigitFirst(tokens, now: now, calendar: cal)
        }
        throw NaturalDeadlineError.unrecognized
    }

    /// Applies the user's chosen time to a plain-date result (the creation flow's time
    /// prompt). The result must be in the future.
    public static func applyingTime(
        hour: Int, minute: Int, to parsed: ParsedDeadline,
        now: Date, calendar: Calendar, timeZone: TimeZone
    ) throws -> ParsedDeadline {
        guard (0...23).contains(hour), (0...59).contains(minute) else {
            throw NaturalDeadlineError.invalidTime
        }
        var cal = calendar
        cal.timeZone = timeZone
        var comps = cal.dateComponents([.year, .month, .day], from: parsed.deadline)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        guard let moment = cal.date(from: comps) else { throw NaturalDeadlineError.invalidTime }
        guard moment > now else { throw NaturalDeadlineError.alreadyPassed }
        return ParsedDeadline(
            deadline: moment, approachWindow: datedApproachWindow, kind: .dated,
            timePromptRequired: false)
    }

    // MARK: - Tokens and routing

    /// Lowercased words; commas are dropped and `@` reads as `at`.
    private static func tokenize(_ input: String) -> [String] {
        input.lowercased()
            .replacingOccurrences(of: ",", with: " ")
            .replacingOccurrences(of: "@", with: " at ")
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
    }

    private static func withoutLeadingAt(_ tokens: [String]) -> [String] {
        tokens.first == "at" ? Array(tokens.dropFirst()) : tokens
    }

    /// Input that starts with a digit is a day-first date ("15 nov"), a duration ("5m",
    /// "1h30m") or a bare clock ("5pm", "17:00"), tried in that order. Only when the duration
    /// scan reports `unrecognized` is a clock considered, so a duration's own errors (zero,
    /// too large, repeated unit) are returned as they are.
    private static func parseDigitFirst(_ tokens: [String], now: Date, calendar cal: Calendar) throws -> ParsedDeadline {
        if tokens.count >= 2, let day = dayNumber(tokens[0]), let month = monthNumber(tokens[1]) {
            return try parseDate(day: day, month: month, rest: Array(tokens.dropFirst(2)), now: now, calendar: cal)
        }
        do {
            return try parseQuick(tokens, now: now, calendar: cal)
        } catch NaturalDeadlineError.unrecognized {
            guard looksLikeClock(tokens.joined()) else { throw NaturalDeadlineError.unrecognized }
            return try parseBareClock(tokens, now: now, calendar: cal)
        }
    }

    // MARK: - Durations: [in] <N> <unit> [<N> <unit> ...]

    /// One or more amount/unit pairs, each unit at most once, in any order: "20 min",
    /// "1h30m", "1 day 2 hours", "2 weeks", "90 seconds", "an hour", "half an hour",
    /// "1 hour and 30 minutes". The pairs are added in one calendar step, so days and weeks
    /// keep wall-clock time across DST.
    private static func parseQuick(_ args: [String], now: Date, calendar cal: Calendar) throws -> ParsedDeadline {
        let text = expandWordAmounts(args.filter { $0 != "and" }).joined(separator: " ")
        let chars = Array(text)
        var i = 0
        func skipSpaces() { while i < chars.count, chars[i].isWhitespace { i += 1 } }

        var components = DateComponents()
        var seen = Set<Calendar.Component>()
        skipSpaces()
        guard i < chars.count else { throw NaturalDeadlineError.unrecognized }

        while i < chars.count {
            guard isDigit(chars[i]) else { throw NaturalDeadlineError.unrecognized }
            var digits = ""
            while i < chars.count, isDigit(chars[i]) { digits.append(chars[i]); i += 1 }
            skipSpaces()
            var unit = ""
            while i < chars.count, chars[i].isLetter { unit.append(chars[i]); i += 1 }
            guard !unit.isEmpty else { throw NaturalDeadlineError.unrecognized }

            guard digits.count <= 6, let amount = Int(digits) else {
                throw NaturalDeadlineError.amountTooLarge
            }
            guard amount > 0 else { throw NaturalDeadlineError.nonPositiveAmount }
            guard amount <= maxAmount else { throw NaturalDeadlineError.amountTooLarge }

            guard let component = unitComponent(unit) else { throw NaturalDeadlineError.unrecognized }
            guard seen.insert(component).inserted else { throw NaturalDeadlineError.repeatedUnit }
            components.setValue(amount, for: component)
            skipSpaces()
        }

        guard let deadline = cal.date(byAdding: components, to: now) else {
            throw NaturalDeadlineError.unrecognized
        }
        return ParsedDeadline(
            deadline: deadline, approachWindow: quickApproachWindow, kind: .quick,
            timePromptRequired: false)
    }

    private static func unitComponent(_ word: String) -> Calendar.Component? {
        switch word {
        case "s", "sec", "secs", "second", "seconds": return .second
        case "min", "m", "mins", "minute", "minutes": return .minute
        case "h", "hr", "hrs", "hour", "hours": return .hour
        case "d", "day", "days": return .day
        case "w", "wk", "wks", "week", "weeks": return .weekOfYear
        default: return nil
        }
    }

    /// Rewrites `a`/`an` before a unit as `1`, and `half` (an) hour/minute/day/week as the
    /// equivalent whole amount in a smaller unit, so the digit scanner reads them: "an hour"
    /// is "1 hour"; "half an hour" is "30 min"; "half a day" is "12 hours".
    private static func expandWordAmounts(_ tokens: [String]) -> [String] {
        var out: [String] = []
        var i = 0
        while i < tokens.count {
            let token = tokens[i]
            if token == "half" {
                var j = i + 1
                if j < tokens.count, tokens[j] == "a" || tokens[j] == "an" { j += 1 }
                if j < tokens.count, let unit = unitComponent(tokens[j]), let half = halfOf(unit) {
                    out.append(contentsOf: half)
                    i = j + 1
                    continue
                }
            }
            if token == "a" || token == "an", i + 1 < tokens.count, unitComponent(tokens[i + 1]) != nil {
                out.append("1")
                i += 1
                continue
            }
            out.append(token)
            i += 1
        }
        return out
    }

    private static func halfOf(_ unit: Calendar.Component) -> [String]? {
        switch unit {
        case .minute: return ["30", "sec"]
        case .hour: return ["30", "min"]
        case .day: return ["12", "hours"]
        case .weekOfYear: return ["84", "hours"]
        default: return nil
        }
    }

    // MARK: - Dates: <Mon> <D> or <D> <Mon>, then optional year and time

    private static func parseDate(
        day: Int, month: Int, rest: [String], now: Date, calendar cal: Calendar
    ) throws -> ParsedDeadline {
        guard (1...31).contains(day) else { throw NaturalDeadlineError.invalidDate }

        var remaining = rest
        var year: Int?
        if let candidate = remaining.first, candidate.count == 4, candidate.allSatisfy(isDigit),
           let value = Int(candidate) {
            year = value
            remaining.removeFirst()
        }
        let hadAt = remaining.first == "at"
        remaining = withoutLeadingAt(remaining)
        var time: (hour: Int, minute: Int)?
        if remaining.isEmpty {
            if hadAt { throw NaturalDeadlineError.missingTime }
        } else {
            time = try parseClock(remaining)
        }

        let today = cal.startOfDay(for: now)
        let currentYear = cal.component(.year, from: now)
        let hour = time?.hour ?? suggestedHour
        let minute = time?.minute ?? 0

        let moment: Date
        if let year {
            guard year <= currentYear + 100 else { throw NaturalDeadlineError.invalidDate }
            guard let date = exactDate(year: year, month: month, day: day, hour: hour, minute: minute, calendar: cal) else {
                throw NaturalDeadlineError.invalidDate
            }
            guard cal.startOfDay(for: date) >= today else { throw NaturalDeadlineError.alreadyPassed }
            moment = date
        } else {
            // Next occurrence: this year if the day is today or later, else next year.
            // Searches ahead so Feb 29 lands on the next leap year.
            var found: Date?
            for candidateYear in currentYear...(currentYear + 8) {
                guard let date = exactDate(
                    year: candidateYear, month: month, day: day, hour: hour, minute: minute, calendar: cal),
                    cal.startOfDay(for: date) >= today else { continue }
                found = date
                break
            }
            guard let date = found else { throw NaturalDeadlineError.invalidDate }
            moment = date
        }

        // A date alone asks for a time. A date with a time must be in the future.
        if time == nil {
            return ParsedDeadline(
                deadline: moment, approachWindow: datedApproachWindow, kind: .dated,
                timePromptRequired: true)
        }
        guard moment > now else { throw NaturalDeadlineError.alreadyPassed }
        return dated(moment)
    }

    /// Calendar is lenient and rolls impossible dates over, so the components are verified.
    private static func exactDate(
        year: Int, month: Int, day: Int, hour: Int, minute: Int, calendar cal: Calendar
    ) -> Date? {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        guard let date = cal.date(from: comps) else { return nil }
        let back = cal.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return date
    }

    /// A day of the month with an optional ordinal suffix: `15`, `15th`, `1st`. Any one or
    /// two digit number is returned so an out-of-range day is `invalidDate`, not unrecognised.
    private static func dayNumber(_ token: String) -> Int? {
        var digits = token
        for suffix in ["st", "nd", "rd", "th"] where token.hasSuffix(suffix) {
            digits = String(token.dropLast(2))
            break
        }
        guard !digits.isEmpty, digits.count <= 2, digits.allSatisfy(isDigit) else { return nil }
        return Int(digits)
    }

    // MARK: - Clock

    /// A clock time: `5pm`, `5 pm`, `5:30pm`, 24-hour `17:00` (the colon is required),
    /// `noon` or `midnight`. 12-hour times need an hour from 1 to 12.
    private static func parseClock(_ tokens: [String]) throws -> (hour: Int, minute: Int) {
        let joined = tokens.joined()
        guard !joined.isEmpty else { throw NaturalDeadlineError.missingTime }
        if joined == "noon" { return (12, 0) }
        if joined == "midnight" { return (0, 0) }

        var body = Substring(joined)
        var isPM: Bool?
        if body.hasSuffix("pm") {
            isPM = true
            body = body.dropLast(2)
        } else if body.hasSuffix("am") {
            isPM = false
            body = body.dropLast(2)
        }
        let parts = body.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 1 || parts.count == 2 else { throw NaturalDeadlineError.invalidTime }
        guard !parts[0].isEmpty, parts[0].count <= 2, parts[0].allSatisfy(isDigit),
              let hourValue = Int(parts[0]) else {
            throw NaturalDeadlineError.invalidTime
        }
        var minute = 0
        if parts.count == 2 {
            guard parts[1].count == 2, parts[1].allSatisfy(isDigit),
                  let m = Int(parts[1]), (0...59).contains(m) else {
                throw NaturalDeadlineError.invalidTime
            }
            minute = m
        }
        if let isPM {
            guard (1...12).contains(hourValue) else { throw NaturalDeadlineError.invalidTime }
            return (hourValue % 12 + (isPM ? 12 : 0), minute)
        }
        // No am/pm: only 24-hour with a colon is a time; a bare number is not.
        guard parts.count == 2, (0...23).contains(hourValue) else { throw NaturalDeadlineError.invalidTime }
        return (hourValue, minute)
    }

    /// Whether text has the shape of a clock (`5pm`, `5:30`, `17:00am`) without checking the
    /// numbers, so `13pm` is reported as an invalid time while `20 min extra` is not a clock.
    private static func looksLikeClock(_ text: String) -> Bool {
        var body = Substring(text)
        var hasMeridiem = false
        if body.hasSuffix("am") || body.hasSuffix("pm") {
            body = body.dropLast(2)
            hasMeridiem = true
        }
        let parts = body.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return false }
        guard parts.allSatisfy({ !$0.isEmpty && $0.count <= 2 && $0.allSatisfy(isDigit) }) else { return false }
        return hasMeridiem || parts.count == 2
    }

    /// A bare time: the next moment the clock shows it. Later today if that is still ahead,
    /// otherwise tomorrow.
    private static func parseBareClock(_ tokens: [String], now: Date, calendar cal: Calendar) throws -> ParsedDeadline {
        let (hour, minute) = try parseClock(withoutLeadingAt(tokens))
        guard let today = resolveMoment(dayOffset: 0, hour: hour, minute: minute, now: now, calendar: cal),
              let tomorrow = resolveMoment(dayOffset: 1, hour: hour, minute: minute, now: now, calendar: cal)
        else { throw NaturalDeadlineError.unrecognized }
        return dated(today > now ? today : tomorrow)
    }

    // MARK: - Helpers

    private static func dated(_ moment: Date) -> ParsedDeadline {
        ParsedDeadline(
            deadline: moment, approachWindow: datedApproachWindow, kind: .dated,
            timePromptRequired: false)
    }

    private static func resolveMoment(
        dayOffset: Int, hour: Int, minute: Int, now: Date, calendar cal: Calendar
    ) -> Date? {
        guard let day = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: now)) else {
            return nil
        }
        var comps = cal.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return cal.date(from: comps)
    }

    private static func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }

    /// Calendar weekday numbers: 1 = Sunday ... 7 = Saturday.
    private static func weekdayNumber(_ s: String) -> Int? {
        switch s {
        case "sun", "sunday": return 1
        case "mon", "monday": return 2
        case "tue", "tuesday": return 3
        case "wed", "wednesday": return 4
        case "thu", "thursday": return 5
        case "fri", "friday": return 6
        case "sat", "saturday": return 7
        default: return nil
        }
    }

    private static func monthNumber(_ s: String) -> Int? {
        switch s {
        case "jan", "january": return 1
        case "feb", "february": return 2
        case "mar", "march": return 3
        case "apr", "april": return 4
        case "may": return 5
        case "jun", "june": return 6
        case "jul", "july": return 7
        case "aug", "august": return 8
        case "sep", "sept", "september": return 9
        case "oct", "october": return 10
        case "nov", "november": return 11
        case "dec", "december": return 12
        default: return nil
        }
    }
}
