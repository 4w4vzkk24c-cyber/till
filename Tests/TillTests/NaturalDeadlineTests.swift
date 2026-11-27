import Foundation
import Testing
@testable import Till

@Suite struct NaturalDeadlineTests {
    typealias C = TestClock

    private func parse(_ s: String, now: Date = C.now) throws -> ParsedDeadline {
        try NaturalDeadline.parse(s, now: now, calendar: C.calendar, timeZone: C.zone)
    }

    // MARK: quick

    @Test func quickMinutes() throws {
        let p = try parse("in 20 min")
        #expect(p.deadline == C.now.addingTimeInterval(20 * 60))
        #expect(p.kind == .quick)
        #expect(p.approachWindow == 1800)
        #expect(p.timePromptRequired == false)
    }

    @Test(arguments: ["in 20m", "IN  20   Minutes", "in 20 mins", "  in 20 min  ", "in 20min"])
    func quickSpellings(_ input: String) throws {
        #expect(try parse(input).deadline == C.now.addingTimeInterval(20 * 60))
    }

    @Test func quickHoursAndDays() throws {
        #expect(try parse("in 2 hours").deadline == C.now.addingTimeInterval(2 * 3600))
        #expect(try parse("in 3 days").deadline == C.at(2026, 11, 6, 10, 0))
        #expect(try parse("in 3 d").kind == .quick)
    }

    @Test func quickDaysAcrossMonthBoundary() throws {
        let now = C.at(2026, 1, 31, 10, 0)
        #expect(try parse("in 1d", now: now).deadline == C.at(2026, 2, 1, 10, 0))
    }

    @Test func quickDayAcrossSpringForwardKeepsWallClock() throws {
        let now = C.at(2026, 3, 7, 12, 0)
        let p = try parse("in 1 day", now: now)
        #expect(p.deadline == C.at(2026, 3, 8, 12, 0))
        #expect(p.deadline.timeIntervalSince(now) == 23 * 3600)
    }

    @Test func quickDayAcrossFallBackKeepsWallClock() throws {
        let now = C.at(2026, 10, 31, 12, 0)
        let p = try parse("in 1 day", now: now)
        #expect(p.deadline == C.at(2026, 11, 1, 12, 0))
        #expect(p.deadline.timeIntervalSince(now) == 25 * 3600)
    }

    @Test(arguments: [
        "in 1h30m", "in 1h 30m", "in 1 h 30 m", "in 1 hour 30 minutes", "in 1 hour and 30 minutes",
        "in 1 hour, 30 minutes", "1h30m", "1 hour 30 min", "in 30 min 1 hour",
    ])
    func compoundDurations(_ input: String) throws {
        let p = try parse(input)
        #expect(p.deadline == C.now.addingTimeInterval(90 * 60))
        #expect(p.kind == .quick && p.approachWindow == 1800 && !p.timePromptRequired)
    }

    @Test func compoundWithDays() throws {
        #expect(try parse("in 1 day 2 hours").deadline == C.at(2026, 11, 4, 12, 0))
        #expect(try parse("1 day 2 hours").deadline == C.at(2026, 11, 4, 12, 0))
        #expect(try parse("1d 2h 15m").deadline == C.at(2026, 11, 4, 12, 15))
    }

    @Test func compoundDayAcrossSpringForwardKeepsWallClock() throws {
        let now = C.at(2026, 3, 7, 12, 0)
        let p = try parse("in 1 day 2 hours", now: now)
        #expect(p.deadline == C.at(2026, 3, 8, 14, 0))
        #expect(p.deadline.timeIntervalSince(now) == 25 * 3600)
    }

    @Test(arguments: ["20 min", "20m", "3 days", "IN 3 days", "  2 hours "])
    func inIsOptional(_ input: String) throws {
        #expect(try parse(input).kind == .quick)
    }

    @Test(arguments: ["in 1 hour 2 hours", "in 5 min 5 min", "1h 2h", "in 1 h 30 min 5 m"])
    func repeatedUnitIsAnError(_ input: String) {
        #expect(throws: NaturalDeadlineError.repeatedUnit) { try parse(input) }
    }

    @Test(arguments: ["20", "20 min extra", "5 5 min", "min 5", "in 1 hour 30", "a fortnight", "in a"])
    func malformedDurationsStayUnrecognized(_ input: String) {
        #expect(throws: NaturalDeadlineError.unrecognized) { try parse(input) }
    }

    @Test func eachAmountIsStillValidated() {
        #expect(throws: NaturalDeadlineError.nonPositiveAmount) { try parse("in 1 hour 0 min") }
        #expect(throws: NaturalDeadlineError.amountTooLarge) { try parse("in 1 hour 100001 min") }
    }

    @Test func quickErrors() {
        #expect(throws: NaturalDeadlineError.nonPositiveAmount) { try parse("in 0 min") }
        #expect(throws: NaturalDeadlineError.unrecognized) { try parse("in 5 fortnights") }
        #expect(throws: NaturalDeadlineError.unrecognized) { try parse("in") }
        #expect(throws: NaturalDeadlineError.unrecognized) { try parse("in soon") }
        #expect(throws: NaturalDeadlineError.amountTooLarge) { try parse("in 9999999 min") }
        #expect(throws: NaturalDeadlineError.amountTooLarge) { try parse("in 100001 min") }
    }

    @Test func emptyInput() {
        #expect(throws: NaturalDeadlineError.empty) { try parse("") }
        #expect(throws: NaturalDeadlineError.empty) { try parse("   ") }
    }

    @Test func everyErrorHasAHint() {
        let all: [NaturalDeadlineError] = [
            .empty, .unrecognized, .repeatedUnit, .nonPositiveAmount, .amountTooLarge,
            .missingTime, .invalidTime, .invalidDate, .alreadyPassed,
        ]
        for e in all { #expect(!e.hint.isEmpty) }
    }

    // MARK: weekday / clock (now = Tue 2026-11-03 10:00)

    @Test func weekdayClock() throws {
        let p = try parse("Fri 5pm")
        #expect(p.deadline == C.at(2026, 11, 6, 17, 0))
        #expect(p.kind == .dated)
        #expect(p.approachWindow == 7200)
        #expect(p.timePromptRequired == false)
        #expect(try parse("fri 5:30pm").deadline == C.at(2026, 11, 6, 17, 30))
        #expect(try parse("Friday 5 pm").deadline == C.at(2026, 11, 6, 17, 0))
        #expect(try parse("fri 12am").deadline == C.at(2026, 11, 6, 0, 0))
        #expect(try parse("fri 12pm").deadline == C.at(2026, 11, 6, 12, 0))
        #expect(try parse("FRI 9:05AM").deadline == C.at(2026, 11, 6, 9, 5))
    }

    @Test func sameWeekdayLaterTodayStaysToday() throws {
        #expect(try parse("tue 11am").deadline == C.at(2026, 11, 3, 11, 0))
    }

    @Test func sameWeekdayAlreadyPastRollsToNextWeek() throws {
        #expect(try parse("tue 9am").deadline == C.at(2026, 11, 10, 9, 0))
        #expect(try parse("tue 10am").deadline == C.at(2026, 11, 10, 10, 0)) // == now rolls
    }

    @Test func todayAndTomorrow() throws {
        #expect(try parse("today 5pm").deadline == C.at(2026, 11, 3, 17, 0))
        #expect(try parse("tomorrow 9am").deadline == C.at(2026, 11, 4, 9, 0))
        #expect(throws: NaturalDeadlineError.alreadyPassed) { try parse("today 9am") }
        #expect(throws: NaturalDeadlineError.alreadyPassed) { try parse("today 10am") }
    }

    @Test func missingAndInvalidTime() {
        #expect(throws: NaturalDeadlineError.missingTime) { try parse("fri") }
        #expect(throws: NaturalDeadlineError.missingTime) { try parse("tomorrow") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("fri 13pm") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("fri 0am") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("fri 5:60pm") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("fri 5:3pm") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("fri 5pm please") }
    }

    @Test func springForwardGapStillResolvesToThatDay() throws {
        // 02:30 does not exist on Sun 2026-03-08; Calendar's standard disambiguation applies.
        let now = C.at(2026, 3, 6, 12, 0)
        let p = try parse("sun 2:30am", now: now)
        #expect(p.deadline > now)
        #expect(C.parts(p.deadline).day == 8)
        #expect(C.parts(p.deadline).month == 3)
    }

    @Test func fallBackRepeatedHourStaysOnThatDay() throws {
        // 01:30 happens twice on Sun 2026-11-01.
        let now = C.at(2026, 10, 30, 12, 0)
        let p = try parse("sun 1:30am", now: now)
        let c = C.parts(p.deadline)
        #expect(c.month == 11 && c.day == 1 && c.hour == 1 && c.minute == 30)
    }

    // MARK: plain date

    @Test func plainDateRequiresTimePrompt() throws {
        let p = try parse("Nov 15")
        #expect(p.deadline == C.at(2026, 11, 15, 9, 0))
        #expect(p.timePromptRequired == true)
        #expect(p.kind == .dated)
        #expect(p.approachWindow == 7200)
        #expect(try parse("november 15").deadline == C.at(2026, 11, 15, 9, 0))
        #expect(try parse("  NOV   15 ").timePromptRequired == true)
    }

    @Test func plainDateRollsToNextYear() throws {
        #expect(try parse("Nov 2").deadline == C.at(2027, 11, 2, 9, 0))
        #expect(try parse("jan 1", now: C.at(2026, 12, 31, 10, 0)).deadline == C.at(2027, 1, 1, 9, 0))
    }

    @Test func plainDateTodayStaysThisYear() throws {
        // Interpretation: same-day input keeps this year; the time prompt validates the
        // final moment (see applyingTime tests).
        let p = try parse("nov 3")
        #expect(p.deadline == C.at(2026, 11, 3, 9, 0))
        #expect(p.timePromptRequired == true)
    }

    @Test func leapDay() throws {
        #expect(try parse("Feb 29").deadline == C.at(2028, 2, 29, 9, 0))
        #expect(try parse("Feb 29", now: C.at(2028, 3, 1, 10, 0)).deadline == C.at(2032, 2, 29, 9, 0))
        #expect(try parse("Feb 29", now: C.at(2028, 2, 29, 8, 0)).deadline == C.at(2028, 2, 29, 9, 0))
    }

    @Test func impossibleDates() {
        #expect(throws: NaturalDeadlineError.invalidDate) { try parse("Feb 30") }
        #expect(throws: NaturalDeadlineError.invalidDate) { try parse("Apr 31") }
        #expect(throws: NaturalDeadlineError.invalidDate) { try parse("Nov 32") }
        #expect(throws: NaturalDeadlineError.invalidDate) { try parse("Nov 0") }
    }

    @Test func malformedDates() {
        #expect(throws: NaturalDeadlineError.unrecognized) { try parse("nov") }
        #expect(throws: NaturalDeadlineError.unrecognized) { try parse("nov fifteen") }
        #expect(throws: NaturalDeadlineError.unrecognized) { try parse("blah") }
    }

    // MARK: time prompt

    @Test func applyingChosenTime() throws {
        let date = try parse("Nov 15")
        let p = try NaturalDeadline.applyingTime(
            hour: 14, minute: 30, to: date, now: C.now, calendar: C.calendar, timeZone: C.zone)
        #expect(p.deadline == C.at(2026, 11, 15, 14, 30))
        #expect(p.timePromptRequired == false)
        #expect(p.kind == .dated)
    }

    @Test func applyingTimeRejectsPastAndInvalid() throws {
        let today = try parse("nov 3")
        #expect(throws: NaturalDeadlineError.alreadyPassed) {
            try NaturalDeadline.applyingTime(
                hour: 9, minute: 0, to: today, now: C.now, calendar: C.calendar, timeZone: C.zone)
        }
        let later = try NaturalDeadline.applyingTime(
            hour: 15, minute: 0, to: today, now: C.now, calendar: C.calendar, timeZone: C.zone)
        #expect(later.deadline == C.at(2026, 11, 3, 15, 0))
        #expect(throws: NaturalDeadlineError.invalidTime) {
            try NaturalDeadline.applyingTime(
                hour: 24, minute: 0, to: today, now: C.now, calendar: C.calendar, timeZone: C.zone)
        }
    }
}

/// The wider grammar (operator decision 2026-11-27): weeks and fuzzy durations, bare and
/// 24-hour times, date and time together. `C.now` is Tue 2026-11-03 10:00 America/Chicago.
@Suite struct NaturalDeadlineGrammarTests {
    typealias C = TestClock

    private func parse(_ s: String, now: Date = C.now) throws -> ParsedDeadline {
        try NaturalDeadline.parse(s, now: now, calendar: C.calendar, timeZone: C.zone)
    }

    // MARK: weeks, seconds, fuzzy amounts

    @Test func weeks() throws {
        #expect(try parse("in 2 weeks").deadline == C.at(2026, 11, 17, 10, 0))
        #expect(try parse("in 1 wk").deadline == C.at(2026, 11, 10, 10, 0))
        #expect(try parse("3w").deadline == C.at(2026, 11, 24, 10, 0))
        #expect(try parse("in 1 week 2 days").deadline == C.at(2026, 11, 12, 10, 0))
    }

    @Test func aWeekKeepsWallClockAcrossSpringForward() throws {
        let now = C.at(2026, 3, 7, 12, 0)
        let p = try parse("in 1 week", now: now)
        #expect(p.deadline == C.at(2026, 3, 14, 12, 0))
        #expect(p.deadline.timeIntervalSince(now) == 167 * 3600)
    }

    @Test func seconds() throws {
        #expect(try parse("in 90 seconds").deadline == C.now.addingTimeInterval(90))
        #expect(try parse("45s").deadline == C.now.addingTimeInterval(45))
        #expect(try parse("1 min 30 s").deadline == C.now.addingTimeInterval(90))
    }

    @Test func aAndAnMeanOne() throws {
        #expect(try parse("in a week").deadline == C.at(2026, 11, 10, 10, 0))
        #expect(try parse("a week").deadline == C.at(2026, 11, 10, 10, 0))
        #expect(try parse("in an hour").deadline == C.at(2026, 11, 3, 11, 0))
        #expect(try parse("an hour").deadline == C.at(2026, 11, 3, 11, 0))
        #expect(try parse("in a day").deadline == C.at(2026, 11, 4, 10, 0))
        #expect(try parse("in an hour and 30 minutes").deadline == C.at(2026, 11, 3, 11, 30))
    }

    @Test func halfOfAUnit() throws {
        #expect(try parse("in half an hour").deadline == C.at(2026, 11, 3, 10, 30))
        #expect(try parse("half an hour").deadline == C.at(2026, 11, 3, 10, 30))
        #expect(try parse("half hour").deadline == C.at(2026, 11, 3, 10, 30))
        #expect(try parse("in half a minute").deadline == C.now.addingTimeInterval(30))
        #expect(try parse("in half a day").deadline == C.at(2026, 11, 3, 22, 0))
        #expect(try parse("in half a week").deadline == C.at(2026, 11, 6, 22, 0))
    }

    @Test func newUnitsKeepTheLimitsAndTheOncePerUnitRule() {
        #expect(throws: NaturalDeadlineError.amountTooLarge) { try parse("in 100001 weeks") }
        #expect(throws: NaturalDeadlineError.nonPositiveAmount) { try parse("in 0 weeks") }
        #expect(throws: NaturalDeadlineError.repeatedUnit) { try parse("in 1 week 1 wk") }
        #expect(throws: NaturalDeadlineError.repeatedUnit) { try parse("in 5 s 5 sec") }
    }

    // MARK: clock forms after a day

    @Test func twentyFourHourTimesAndNoonAndMidnight() throws {
        #expect(try parse("fri 17:00").deadline == C.at(2026, 11, 6, 17, 0))
        #expect(try parse("fri 9:30").deadline == C.at(2026, 11, 6, 9, 30))
        #expect(try parse("fri noon").deadline == C.at(2026, 11, 6, 12, 0))
        #expect(try parse("fri midnight").deadline == C.at(2026, 11, 6, 0, 0))
        #expect(try parse("tomorrow noon").deadline == C.at(2026, 11, 4, 12, 0))
    }

    @Test func atAndAtSignAreAccepted() throws {
        #expect(try parse("tomorrow at 5pm").deadline == C.at(2026, 11, 4, 17, 0))
        #expect(try parse("fri @ 5pm").deadline == C.at(2026, 11, 6, 17, 0))
        #expect(try parse("fri @5pm").deadline == C.at(2026, 11, 6, 17, 0))
    }

    @Test func invalidClocksStayInvalid() {
        for input in ["fri 24:00", "fri 17:60", "fri 25:00", "fri 9", "fri 13pm", "fri 0am", "fri 5:3pm", "fri 5pm please"] {
            #expect(throws: NaturalDeadlineError.invalidTime, "\(input)") { try parse(input) }
        }
    }

    // MARK: a bare time means the next time the clock shows it

    @Test func aBareTimeLaterTodayIsToday() throws {
        for input in ["5pm", "5 pm", "at 5pm", "17:00", "at 17:00"] {
            let p = try parse(input)
            #expect(p.deadline == C.at(2026, 11, 3, 17, 0), "\(input)")
            #expect(p.kind == .dated && !p.timePromptRequired)
        }
        #expect(try parse("noon").deadline == C.at(2026, 11, 3, 12, 0))
    }

    @Test func aBareTimeAlreadyPastIsTomorrow() throws {
        #expect(try parse("9am").deadline == C.at(2026, 11, 4, 9, 0))
        #expect(try parse("9:30 am").deadline == C.at(2026, 11, 4, 9, 30))
        #expect(try parse("midnight").deadline == C.at(2026, 11, 4, 0, 0))
        #expect(try parse("10am").deadline == C.at(2026, 11, 4, 10, 0))      // exactly now counts as past
    }

    @Test func bareTimeErrors() {
        #expect(throws: NaturalDeadlineError.missingTime) { try parse("at") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("noon please") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("13pm") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("5:60pm") }
    }

    // MARK: routing: minutes, clocks and dates all start with a digit

    @Test func digitsRouteToTheRightKind() throws {
        #expect(try parse("5m").deadline == C.now.addingTimeInterval(5 * 60))
        #expect(try parse("5 min").kind == .quick)
        #expect(try parse("5pm").deadline == C.at(2026, 11, 3, 17, 0))
        #expect(try parse("17:00").kind == .dated)
        #expect(try parse("15 nov").timePromptRequired)
        #expect(throws: NaturalDeadlineError.unrecognized) { try parse("15 xyz") }
    }

    // MARK: a date and a time together

    @Test func monthFirstWithATime() throws {
        #expect(try parse("Nov 15 5pm").deadline == C.at(2026, 11, 15, 17, 0))
        #expect(try parse("Nov 15 at 5:30pm").deadline == C.at(2026, 11, 15, 17, 30))
        #expect(try parse("nov 15 17:00").deadline == C.at(2026, 11, 15, 17, 0))
        #expect(try parse("Nov 15 5pm").timePromptRequired == false)
    }

    @Test func dayFirstAndOrdinals() throws {
        #expect(try parse("15 Nov").timePromptRequired)
        #expect(try parse("15 Nov").deadline == C.at(2026, 11, 15, 9, 0))
        #expect(try parse("15th nov 5pm").deadline == C.at(2026, 11, 15, 17, 0))
        #expect(try parse("Nov 15th").timePromptRequired)
        #expect(try parse("1st dec").deadline == C.at(2026, 12, 1, 9, 0))
        #expect(try parse("3 nov 5pm").deadline == C.at(2026, 11, 3, 17, 0))
    }

    @Test func aYear() throws {
        #expect(try parse("15 November 2027").deadline == C.at(2027, 11, 15, 9, 0))
        #expect(try parse("15 November 2027").timePromptRequired)
        #expect(try parse("Nov 15, 2027 9am").deadline == C.at(2027, 11, 15, 9, 0))
        #expect(try parse("Nov 15 2027 at noon").deadline == C.at(2027, 11, 15, 12, 0))
        #expect(try parse("feb 29 2028 9am").deadline == C.at(2028, 2, 29, 9, 0))
    }

    @Test func dateAndTimeErrors() {
        #expect(throws: NaturalDeadlineError.alreadyPassed) { try parse("Nov 3 9am") }       // earlier today
        #expect(throws: NaturalDeadlineError.alreadyPassed) { try parse("Nov 15 2025") }
        #expect(throws: NaturalDeadlineError.invalidDate) { try parse("Feb 29 2027") }
        #expect(throws: NaturalDeadlineError.invalidDate) { try parse("Nov 15 2200") }
        #expect(throws: NaturalDeadlineError.missingTime) { try parse("Nov 15 at") }
        #expect(throws: NaturalDeadlineError.invalidTime) { try parse("Nov 15 5pm please") }
    }

    @Test func aTimeLaterTodayOnTodaysDateWorksAndYesterdayRollsToNextYear() throws {
        #expect(try parse("Nov 3 11am").deadline == C.at(2026, 11, 3, 11, 0))
        #expect(try parse("Nov 2 5pm").deadline == C.at(2027, 11, 2, 17, 0))
    }

    // MARK: messages

    @Test func theHintsNameTheNewForms() {
        #expect(NaturalDeadlineError.invalidTime.hint.contains("17:00"))
        #expect(NaturalDeadlineError.unrecognized.hint.contains("5pm"))
    }
}

